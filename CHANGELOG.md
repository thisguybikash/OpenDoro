# Changelog

Releases are numbered like `2.1.0`. Betas carry a suffix, like `2.1.0-beta.1`, and are published as
pre-releases. `./release.sh <version>` uses the matching section below as the release notes.

## 2.1.0 (12 December 2026)

OpenDoro 2.1 is lighter, keyboard-first and at home in the menu bar. A session is just a tag and
your durations: start it with a shortcut and get back to work. The window is a small one that opens
under the menu bar icon like a menu, turns the break's colour during a break and shows the time in
large, calm digits. It's drawn in Liquid Glass on macOS 26, answers the pointer like the system's
own controls, and moves smoothly. Sessions and breaks end with real macOS notifications, kept in
Notification Center. Everything since 2.0 is below; the betas' own notes follow.

Your data is upgraded the first time 2.1 runs, after a backup is saved in a `Backup-…` folder in
`~/Library/Application Support/OpenDoro/`. History, streaks, tags and a session in progress are kept.

### Added
- **A new window.** 380 points wide and as tall as its page (up to 600 points, then the page
  scrolls), with no title bar, toolbar, tabs, minimise or zoom: a small × at the top left closes it.
  - It opens from the menu bar icon like a menu, just under the icon; clicking the icon again closes
    it. Drag it anywhere and it opens there from then on.
  - **Keep Window on Top** (on): it stays over other apps, on every desktop and over full-screen
    apps, until you press Esc, click × or click the icon. Off, it's an ordinary window.
  - **The timer, laid out like Flow's:** the session's tag above the time (click it, or press T, to
    pick another), the time in large digits that keep their width as they count (click it to change
    the duration; its tooltip says when the session ends), the cycle as dots with a small bar that
    fills during the session on now, and one soft round **Play/Pause** button.
  - Two glass capsules at the top right: **Skip** and **Reset Cycle**, then **Statistics**,
    **Settings** and **More** (How It Works, Keyboard Shortcuts, About OpenDoro, Quit). Statistics
    and Settings open in the same window with a Back button.
  - **During a break the window fills with the break's colour,** with white text and light glass.
- **Reset Cycle (↺ or ⌘R):** ends the session in progress (saved as incomplete) and goes back to the
  first session. It's off when there's nothing to reset and under Commitment Mode.
- **Keyboard:** ⌘1 the timer, ⌘2 Statistics, ⌘, Settings, ⌘R reset, ⌘W close, Esc back or close.
  On the timer, Space starts and pauses, T opens the tag menu, ← and → step through the cycle.
  Tooltips name the shortcuts.
- **Choose Tag** global shortcut (⌃⌥T): the tag menu opens from the menu bar icon, ready for the
  arrow keys, typing a tag's name and Return, without opening the window. The icon's menu also shows
  each item's shortcut, a Tag submenu and Reset Cycle.
- **Real macOS notifications** when a session or break ends: macOS draws them, keeps them in
  Notification Center until you clear them, follows Focus and Do Not Disturb, and lists OpenDoro in
  System Settings → Notifications. The title says what ended, followed by a motivational quote if
  quotes are on; an **Open** action, or a click, opens OpenDoro on the timer. macOS asks once for
  permission, and Settings → Notifications says so if they're not allowed, with a button to fix it.
- **Settings → Colours:**
  - The colour of sessions, breaks and long breaks: ten swatches, the macOS accent colour, or any
    colour. The session's colour is also the app's accent.
  - Every colour is made lighter or darker where needed, keeping its hue, so it meets WCAG AA in
    light and dark mode.
  - The full-screen break's palette (matching the break, or Midnight, Forest, Ocean, Ember or
    Graphite) and background (Waves, Gradient or Solid).
  - The menu bar icon's colour: off, during breaks, or always. Reset to Defaults.
- **Menu bar icon styles,** all drawn in one look: **Default**, the time on a soft capsule like
  Flow's, filled with the break's colour during a break; **Ring and Time**, a progress ring that fills
  anticlockwise from 12 o'clock with the time; **Circular**, the ring alone; **Classic**, the time
  alone; **Solid**, the time in a rounded rectangle; and **Progress bar**. Two rounded bars show a
  pause.
- **About OpenDoro** is a page of its own: the icon, the version, GitHub and Report an Issue buttons,
  the data folder and the licence.
- **App icon:** a faceted violet glass hourglass on a charcoal tile, drawn in code
  (`Resources/AppIcon/make-icon.swift`).
- **Liquid Glass on macOS 26 and later:** glass buttons, capsules, switches, sliders and bars, with
  pages scrolling under a soft edge. On macOS 14 and 15 the app keeps its earlier look.
- **Hover and press states,** as macOS's own controls have: a round tint behind the header's
  buttons, a capsule behind the tag, a faint tint on rows that open a page, deeper value pills, and
  a × that brightens. Disabled buttons show none.
- **Smooth motion,** with one set of curves and durations: pages fade in with a small slide from the
  side they belong to while the window eases to the new height, Play morphs into Pause, Statistics'
  bars grow and shrink, OpenDoro's own notices slide in from the screen's edge, and the full-screen
  break fades in calmly. Opening and closing the window stays instant. **Reduce Motion** is
  respected: nothing slides, resizes over time or pulses.
- For development: `--data-dir <folder>` runs the app on another data folder; `--ui-check <folder>`
  works the real window with clicks and keys and pictures it; `--readme-shots <folder>` takes the
  README's screenshots with sample data; `--notify-check` confirms notifications reach Notification
  Center.

### Changed
- **Settings, in Flow's layout:** Sessions (Session Duration, Break Duration, Cycle and the
  auto-start switches), then App & Web Blocker and Manage Tags; General (Notifications, Launch,
  Appearance, Ticking Sound and Sync to Calendar on their own pages, Commitment Mode, Keyboard
  Shortcuts); About. Values are tinted pills that open a menu.
- **Statistics and Settings are pages of the main window,** not windows of their own. The "Open
  Statistics in Separate Window" setting and the Mini Window are gone (`opendoro://mini` opens the
  window).
- **A session is a tag and your durations.** Tags are a name and a colour; the durations, cycle and
  auto-start settings are the ones in Settings. Picking a tag while a session runs keeps its time,
  and changing a duration changes the session in progress.
- **"Flow" is now "Session"** and **"Short Break" is now "Break"** everywhere: the timer, the menu
  bar, notifications, Statistics, exports, Calendar, Settings and the script dictionary. Scripts get
  "session" back from `getPhase` and `getTimerStatus`; "flow" is still accepted as input.
- **Violet** is the default colour, taken from the icon, with orchid breaks.
- **Icons are SF Symbols** throughout, at the system's weights and sizes.
- **The screen edges glow in the colour of what comes next:** the break's as a break begins, the
  session's as it ends.
- Notices about blocking (a blocked app, a browser to allow) are drawn like macOS notifications, sit
  above the full-screen break, and stay while the pointer is over them.
- Global shortcuts and Hide Window When Timer Starts are on for new installs; an upgrade keeps your
  settings. Keep Window on Top is turned on once on upgrade, as the window works differently now.
- Calendar events and exports show the session's tag, or "Session".
- Building needs the macOS 26 SDK (Xcode 26 or its command line tools, or later).

### Fixed
- The full-screen break's buttons work on the first click, even when the break starts while you're
  working in another app.
- The break's colour no longer flashes across the screen after a break has ended.
- A session or break that ran out while the Mac slept or OpenDoro wasn't running ends quietly,
  without a glow or sound when you come back.
- Right after Start or resume, the timer no longer shows one second too many (for example 25:01).
- At launch the window no longer opens in the bottom-left corner instead of under the menu bar icon.
- A number still being typed in a duration field is no longer lost on Back, on closing the window, or
  on Start.

## 2.1.0-beta.3 (12 December 2026)

The third beta of 2.1: lighter, keyboard-first and at home in the menu bar. Titles, presets, recents
and New Session are gone: a session is a tag and your durations. Start it with a shortcut and get
back to work. The window is now a small one that opens under the menu bar icon, turns the break's
colour during a break, and shows the time in large, calm digits. You can choose your own colours.

### A new window
- **Small, and sized to its page:** 380 points wide, as tall as the page needs up to 600 points,
  then the page scrolls. No title bar, toolbar or tabs, and no minimise or zoom: a small **×** at the
  top left closes it.
- **Opens from the menu bar** like a menu, just under the icon. Drag it anywhere and it opens there
  from then on (under the icon again if that place is no longer on a screen). Clicking the icon again
  closes it.
- **Keep Window on Top** (on): the window stays over other apps, on every desktop and over full-screen
  apps, until you press Esc, click × or click the menu bar icon. Off, it's an ordinary window. It's
  turned on once for everyone on upgrade, as the window works differently now.
- **The timer is the page it opens on.** At the top right, two glass capsules: **› Skip** and
  **↺ Reset Cycle**, then **Statistics**, **Settings** and **More** (How It Works, Keyboard
  Shortcuts…, About OpenDoro, Quit). Statistics and Settings have a Back button; Esc goes back too.
- **The timer, laid out like Flow's:** the session's tag in plain text above the time (or "Short
  Break" / "Long Break"; a click or T picks the tag), the time in large regular-weight digits that
  keep their width as they count, the cycle as dots with a small bar that fills during the session
  on now, and one soft round **Play/Pause** button in the phase's colour. A small grey × closes the
  window. Clicking the time still changes the duration; its tooltip says when the session ends.
  Tooltips name the shortcuts.
- **During a break the timer fills with the break's colour,** with white text and light glass.
  Statistics and Settings keep the window's own colours.
- **Keys:** ⌘1 the timer, ⌘2 Statistics, ⌘, Settings, ⌘R reset, ⌘W close, Esc back or close. On
  the timer: Space starts and pauses, T opens the tag menu, ← and → step through the cycle.

### Settings, in Flow's layout
- **Sessions:** Session Duration, Break Duration (both breaks in one pill, "5, 30 min", with
  Custom… for any length), Cycle and the two auto-start switches. Then App & Web Blocker and Manage
  Tags.
- **General:** Notifications, Launch, Appearance, Ticking Sound and Sync to Calendar each open their
  own page; Commitment Mode; Keyboard Shortcuts. **Appearance** holds light or dark, Colours, the
  menu bar icon and its colour, the full-screen break and the window switches.
- **About:** About OpenDoro, How It Works, Automation, Feedback & Support (GitHub Issues), then a
  red **Quit OpenDoro** row.
- Values are tinted pills in the session colour, without pop-up arrows. Section headings are in
  sentence case. Icons are on the rows that open a page or a feature. The app header is gone.
- **About OpenDoro** is a page of its own: the icon with a soft glow, the tagline "Focus from the
  keyboard.", the version, GitHub and Report an Issue buttons, what OpenDoro is, the data folder,
  the licence, and the small print.

### Removed
- **New Session** (⌘N and the toolbar's +), **session titles**, **presets** and **recents**, with
  Settings → Presets and the list under the timer. A session is known by its tag on the timer, in the
  menu bar, in Statistics, in exports and in Calendar.
- **The Mini Window.** The main window is small now; `opendoro://mini` opens it.
- The timer's ring and its ‹ › arrows (← and → still step through the cycle), and the toolbar's tabs.
- AppleScript `setTitle`, `getTitle`, `startPreset` and `getAllPresets`, and the
  `opendoro://title` and `opendoro://preset` URLs. `setTag`, `getTag` and `opendoro://tag` stay.
- The Title column in the CSV export, and the Title field in a session's details and in Add Session.

### Added
- **Reset Cycle (↺)** and **⌘R**: ends the session in progress (saved as incomplete) and goes back to
  the first session. It's off when there's nothing to reset and under Commitment Mode.
- **Choose Tag** global shortcut (⌃⌥T): the tag menu opens from the menu bar icon, ready for the arrow
  keys, typing a tag's name and Return, without opening the window.
- **Settings → Colours:**
  - Pick the colour of Session, Short Break and Long Break: ten swatches, the macOS accent colour
    (it follows System Settings), or any colour from the colour panel. Session's colour is also the
    app's accent: buttons, switches, the chart, the streak calendar and the blocked-site page.
  - Any colour is made lighter or darker where needed, keeping its hue, so it meets WCAG AA in light
    and dark mode: white text on the break colour and on buttons at 4.5:1, coloured text at 4.5:1.
  - **Full-screen break palette:** Match Break, made from the colour of the break that's on, or one
    of five palettes (Midnight, Forest, Ocean, Ember, Graphite). White text reads on every one.
  - **Full-screen break background:** Waves (as before), Gradient, or Solid: one flat colour, the
    same as the window during a break, or the palette's colour. The layout of the break is unchanged.
  - **Menu bar icon colour:** Off, During Breaks (as before) or Always, in the phase's colour.
  - Reset to Defaults. The defaults are the beta 2 look: violet sessions, orchid breaks.
- The menu bar icon's menu shows each item's global shortcut, a Tag submenu and Reset Cycle.
- With global shortcuts off, a link under Play/Pause turns them on.
- `--ui-check <folder>` (for development): opens the real window and works it with mouse clicks and
  keys, checking pages, sizes, closing and reopening, the break colour and Keep Window on Top, and
  saves pictures of the window and the menu bar icon. Use it with `--data-dir` and a copy of your data.
- `--readme-shots <folder>` (for development): the README's screenshots, taken from the real window
  in light and dark with sample tags and history. Use it with an empty `--data-dir`.
- New README screenshots of the timer, a break, Statistics, Settings and the menu bar icon.

### Changed
- **Buttons answer the pointer, as macOS's do.** The timer's header buttons show a round tint
  while the pointer is over them and a deeper one while pressed, like toolbar buttons; the tag above
  the time shows a capsule; rows that open a page show a faint rounded tint; value pills deepen; the
  × brightens. Disabled buttons show none.
- **Real macOS notifications, kept in Notification Center.** When a session or break ends, OpenDoro
  now posts a macOS notification, as Flow does: macOS draws it, keeps it in Notification Center
  until you clear it, follows Focus and Do Not Disturb, and lists OpenDoro in System Settings →
  Notifications. It has an **Open** action, and clicking it opens OpenDoro on the timer. macOS asks
  once for permission. OpenDoro still plays its own sound, at its own volume.
  - The title says what ended ("Session completed." or "Break completed.") and, if quotes are on,
    a motivational quote follows (for breaks too). There are no Start or Skip buttons: the timer
    carries on by itself or waits in the menu bar.
  - If OpenDoro isn't allowed to notify yet, or notifications are off for it in System Settings,
    Settings → Notifications says so, with a button to allow them or to open System Settings.
  - The notices about blocking (a blocked app, a browser to allow) stay OpenDoro's own, drawn like a
    macOS notification, since they matter only in the moment.
- **Smoother motion throughout,** with one set of curves and durations (`Motion.swift`):
  - Moving between the timer, Statistics, Settings and their pages, the new page fades in with a
    16-point slide from the side it belongs to (from the right going in, the left coming back), the
    old one fades where it is, and the window eases to the new page's height, keeping its top edge,
    instead of jumping in one frame.
  - Play turns into Pause and back with the system's symbol animation, and the digits dim gently
    when paused.
  - OpenDoro's own notices slide in from the screen's edge as they fade in, like a macOS banner, and out the
    same way.
  - Statistics' bars grow and shrink as you step through weeks or switch Count, Time or the tag
    filter.
  - The full-screen break fades in calmly (half a second) and the round button sinks a little less
    when pressed.
  - Opening and closing the window stays instant, as a menu's does.
  - **Reduce Motion** (System Settings → Accessibility → Display) is respected: nothing slides,
    resizes over time or pulses; fades remain.
- **The timer matches Flow's more closely.** During a break the header's capsules are light Liquid
  Glass with dark icons, a pale wash of the break's colour, and they shimmer as you press them; the
  × is a translucent disc with the × cut out. The header icons are a little larger, and the digits
  are 75 points (they were 84), so the window is 292 points tall, as Flow's is.
- **"Short Break" is now "Break"** everywhere: the timer, the menu bar, Statistics, exports,
  Calendar and Settings. The long break is still "Long Break".
- **The menu bar icon is redrawn.** **Default** (it was called Pill) is now Flow's design: the time
  in white 11.5-point digits on a 44 × 16-point capsule, a faint wash of the menu bar's own colour
  during a session and filled with the break's colour during a break; the time is dimmer before Start
  and while paused. The other styles share one look: a progress ring about 16 points across with
  round ends that fills anticlockwise from 12 o'clock, a small gap on each side before its faint
  track, and two rounded bars while paused. **Ring and Time** (it was called Default) is the ring and
  the time, **Circular** the ring alone (the time is in its tooltip), **Classic** the time alone,
  **Progress bar** a short capsule that fills the same way, and **Solid** the time in a rounded
  rectangle. The ⏸ character before a paused time is gone; the bars show it.
- **Icons are SF Symbols** again, everywhere: the window, Settings, menus and the menu bar, at the
  regular weight and the system's sizes. They're drawn by macOS, so they match the system and every
  text size. The stroke icons of earlier betas and their generator script are gone.
- **Global shortcuts are on** for new installs, and so is Hide Window When Timer Starts. An upgrade
  keeps your settings.
- Changing a duration always changes the session in progress (there are no presets to keep it).
- Picking a tag while a session runs keeps its time; the session is recorded under the new tag.
- About says it plainly: no account, no subscription, no telemetry.

### Upgrading
- Your data is backed up first (`Backup-<date>-v3` in the data folder). The upgrade then removes
  `presets.json` and saves your history without titles. Every session, its tag and its times are kept.
- The timer goes back to your default durations; a session in progress keeps its length.
- Keep Window on Top is turned on once (see above). Turn it off in Settings → General → Appearance.

### Fixed
- **The full-screen break's buttons work on the first click.** A break usually starts while you're
  working in another app, and macOS doesn't always bring OpenDoro forward for it, so a click there
  only brought OpenDoro forward and the button never saw it. The same goes for the notice, which
  also opened under the full-screen break, hidden; it now sits above it.
- **No more break-coloured flash after a break.** The screen edges glowed in the colour of what had
  just ended, so the break's colour flashed once the break was over and a session had begun. They
  now glow in the colour of what comes next: the break's as a break begins, the session's as it
  ends. A session or break that ran out while the Mac slept or OpenDoro wasn't running now ends
  quietly, without a glow or sound when you come back; the notification still shows.

## 2.1.0-beta.2 (11 December 2026)

The second beta of 2.1: a new look. Liquid Glass on macOS 26, a violet palette, new icons and a new app icon.

### Added
- **App icon:** a faceted violet glass hourglass on a charcoal tile, in the Dock, Finder, Settings
  and About. It's cut like a crystal, lit from the upper left: a pale top face, a lavender facet glowing
  toward the waist, and deep violet in the lower bulb, with bright seams where the facets meet. It's
  drawn in code (`Resources/AppIcon/make-icon.swift`), so it can be redrawn at any size.

### Changed
- **New stroke icons** replace the SF Symbols throughout the app and in the menu bar.
  - Settings icons no longer sit on coloured tiles: each is a plain grey icon, the same grey whether
    its setting is on or off. So are the streak flame, the tag filter and the preset banner's icon.
  - The menu bar hourglass draws a little heavier while the timer runs.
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
