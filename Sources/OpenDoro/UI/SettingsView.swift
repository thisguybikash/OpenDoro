import AppKit
import SwiftUI

enum SettingsPage: Hashable {
    case customDurations, notifications, launch, appearance, ticking, colors, tags, tagEdit(UUID), blocker,
         calendar, shortcuts, howItWorks, automation, about
}

@MainActor
final class SettingsNav: ObservableObject {
    static let shared = SettingsNav()
    @Published var path: [SettingsPage] = [] { didSet { forward = path.count >= oldValue.count } }
    /// Whether the last move went deeper or back, for the side a page slides in from.
    private(set) var forward = true
    func open(_ p: SettingsPage) { path = [p] }
    func push(_ p: SettingsPage) { path.append(p) }
    func back() { _ = path.popLast() }
}

struct SettingsView: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav = SettingsNav.shared

    var body: some View {
        Group {
            switch nav.path.last {
            case nil: SettingsRoot(c: c, nav: nav)
            case .customDurations: CustomDurationsPage(c: c, nav: nav)
            case .notifications: NotificationsPage(c: c, nav: nav)
            case .launch: LaunchPage(c: c, nav: nav)
            case .appearance: AppearancePage(c: c, nav: nav)
            case .ticking: TickingPage(c: c, nav: nav)
            case .colors: ColorsPage(c: c, nav: nav)
            case .tags: TagsPage(c: c, nav: nav)
            case .tagEdit(let id): TagEditPage(c: c, nav: nav, tagID: id)
            case .blocker: BlockerPage(c: c, nav: nav)
            case .calendar: CalendarPage(c: c, nav: nav)
            case .shortcuts: ShortcutsPage(c: c, nav: nav)
            case .howItWorks: HowItWorksPage(nav: nav)
            case .automation: AutomationPage(nav: nav)
            case .about: AboutPage(nav: nav)
            }
        }
        .id(nav.path.last)
        .transition(.page(forward: nav.forward))
        .animation(Motion.page, value: nav.path)
        .tint(Theme.accent)
    }
}

// MARK: - Root

/// The app's icon (the hourglass), as in the Dock and Finder. Its artwork has a transparent margin,
/// so it's drawn larger than the space the tile fills. Outside the app bundle (swift run, snapshots)
/// it falls back to an hourglass on an accent tile.
struct AppIconView: View {
    let tile: CGFloat
    var body: some View {
        if let img = NSImage(named: "AppIcon") {
            // The tile is 824 of the icon's 1024 points.
            Image(nsImage: img).resizable().interpolation(.high)
                .frame(width: tile * 1024 / 824, height: tile * 1024 / 824)
                .frame(width: tile, height: tile)
        } else {
            IconView(.hourglass, size: tile * 0.5, weight: tile * 0.045).foregroundStyle(.white)
                .frame(width: tile, height: tile)
                .background(RoundedRectangle(cornerRadius: tile * 0.225, style: .continuous).fill(Theme.accent))
        }
    }
}

/// Settings, in Flow's layout: the session settings first, then what shapes your focus, then the
/// app's own settings, each opening its page, and About.
struct SettingsRoot: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Settings", onBack: { MainRoute.shared.go(.timer) }) {
            SettingsSection(title: "Sessions") {
                sessionDuration
                breakDuration
                SelectionRow(title: "Cycle", selection: Binding(get: { c.durations.cycle }, set: { c.setCycle($0) }),
                             options: Array(1...10)) { "\($0) \($0 == 1 ? "session" : "sessions")" }
                ToggleRow(title: "Start Breaks Automatically", isOn: autoBinding(\.startBreakAutomatically))
                ToggleRow(title: "Start Sessions Automatically", isOn: autoBinding(\.startSessionsAutomatically))
            }

            SettingsSection {
                StandardRow(title: "App & Web Blocker", value: blockerSummary, icon: .shield) { nav.push(.blocker) }
                StandardRow(title: "Manage Tags", value: "\(c.tags.count)", icon: .tag) { nav.push(.tags) }
            }

            SettingsSection(title: "General") {
                StandardRow(title: "Notifications", value: c.settings.allowNotifications ? "On" : "Off", icon: .bell) { nav.push(.notifications) }
                StandardRow(title: "Launch", icon: .power) { nav.push(.launch) }
                StandardRow(title: "Appearance", value: c.settings.appearance.title, icon: .sun) { nav.push(.appearance) }
                StandardRow(title: "Ticking Sound", value: c.settings.enableTickingSound ? "On" : "Off", icon: .clock) { nav.push(.ticking) }
                StandardRow(title: "Sync to Calendar", value: c.settings.syncWithCalendar ? "On" : "Off", icon: .calendar) { nav.push(.calendar) }
                ToggleRow(title: "Commitment Mode", description: "You can't pause, skip or reset a running session.",
                          icon: .lock, isOn: $c.settings.enableCommitmentMode)
                StandardRow(title: "Keyboard Shortcuts", value: c.settings.enableGlobalHotkeys ? "On" : "Off", icon: .keyboard) { nav.push(.shortcuts) }
            }

            SettingsSection(title: "About") {
                StandardRow(title: "About OpenDoro", icon: .info) { nav.push(.about) }
                StandardRow(title: "How It Works", icon: .help) { nav.push(.howItWorks) }
                StandardRow(title: "Automation", icon: .terminal) { nav.push(.automation) }
                StandardRow(title: "Feedback & Support", value: "GitHub", icon: .feedback, chevron: false) { NSWorkspace.shared.open(AppLinks.issues) }
            }

            SettingsSection {
                StandardRow(title: "Quit OpenDoro", chevron: false, role: .destructive) { NSApp.terminate(nil) }
            }

            if let err = c.lastError {
                Text(err).font(.system(size: 11)).foregroundStyle(.red).padding(.horizontal, 12)
            }
        }
    }

    private var blockerSummary: String {
        let a = c.settings.enableAppBlocking ? c.settings.blockedAppBundleIDs.count : 0
        let w = c.settings.enableWebBlocking ? c.settings.webEntries.count : 0
        if a == 0 && w == 0 { return "Off" }
        return [a > 0 ? "\(a) apps" : nil, w > 0 ? "\(w) sites" : nil].compactMap { $0 }.joined(separator: ", ")
    }

    private func options(_ p: Phase) -> [Int] {
        let current = c.durations.minutes(for: p)
        var o = DurationConfig.presetMinutes[p] ?? []
        if !o.contains(current) { o.append(current); o.sort() }
        return o
    }

    private func minutes(_ p: Phase) -> Binding<Int> {
        Binding(get: { c.durations.minutes(for: p) }, set: { c.setDuration(minutes: $0, for: p) })
    }

    private func picker(_ p: Phase) -> some View {
        Picker("", selection: minutes(p)) {
            ForEach(options(p), id: \.self) { Text("\($0) min").tag($0) }
        }
        .pickerStyle(.inline)
        .labelsHidden()
    }

    private var sessionDuration: some View {
        PillMenuRow(title: "Session Duration", value: "\(c.durations.focusMinutes) min") {
            picker(.focus)
            Divider()
            Button("Custom…") { nav.push(.customDurations) }
        }
    }

    /// Both breaks in one pill, short then long: "5, 30 min".
    private var breakDuration: some View {
        PillMenuRow(title: "Break Duration", value: "\(c.durations.shortBreakMinutes), \(c.durations.longBreakMinutes) min") {
            Section("Break") { picker(.shortBreak) }
            Section("Long Break") { picker(.longBreak) }
            Divider()
            Button("Custom…") { nav.push(.customDurations) }
        }
    }

    private func autoBinding(_ kp: WritableKeyPath<DurationConfig, Bool>) -> Binding<Bool> {
        Binding(get: { c.durations[keyPath: kp] }, set: { v in c.editDurations { $0[keyPath: kp] = v } })
    }
}

/// OpenDoro's pages on GitHub.
enum AppLinks {
    static let repository = URL(string: "https://github.com/thisguybikash/opendoro")!
    static let issues = URL(string: "https://github.com/thisguybikash/opendoro/issues")!
    static let license = URL(string: "https://github.com/thisguybikash/opendoro/blob/main/LICENSE")!
}

// MARK: - General pages

struct NotificationsPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav
    @ObservedObject private var system = SystemNotifications.shared

    var body: some View {
        DetailPage(title: "Notifications", onBack: nav.back) {
            SettingsSection {
                ToggleRow(title: "Notifications", description: "A notification when a session or break ends, kept in Notification Center.", isOn: $c.settings.allowNotifications)
                if c.settings.allowNotifications, let note = systemNote {
                    StandardRow(title: note.title, description: note.detail, value: note.button, icon: .bell) { note.run() }
                }
                ToggleRow(title: "Show Motivational Quotes", description: "A new quote in the notice after each session.",
                          isOn: $c.settings.showMotivationalQuotes)
                ToggleRow(title: "Glow Screen Edges", description: "The edges of your screen glow briefly when a session or break ends, in the colour of what comes next.",
                          isOn: $c.settings.glowScreenEdgesOnCompletion)
            }
            SettingsSection(title: "Sounds") {
                SelectionRow(title: "Session Complete", selection: soundBinding(\.sessionCompleteSound), options: ["None"] + Sounds.names) { $0 }
                SelectionRow(title: "Break Complete", selection: soundBinding(\.breakCompleteSound), options: ["None"] + Sounds.names) { $0 }
                SliderRow(title: "Volume", value: $c.settings.notificationsVolume)
            }
        }
    }

    /// Where macOS stands on OpenDoro's notifications, when there's something to do about it.
    private var systemNote: (title: String, detail: String, button: String, run: () -> Void)? {
        switch system.status {
        case .allowed, .unavailable: return nil
        case .notDetermined:
            return ("Allow in macOS", "macOS needs your permission before OpenDoro can show notifications.",
                    "Allow…", { SystemNotifications.shared.requestPermission() })
        case .denied:
            return ("Turned off in System Settings", "OpenDoro can't show notifications until you turn them on there.",
                    "Open", { SystemNotifications.shared.openSystemSettings() })
        }
    }

    private func soundBinding(_ kp: WritableKeyPath<AppSettings, String>) -> Binding<String> {
        Binding(get: { c.settings[keyPath: kp] }, set: { v in
            c.settings[keyPath: kp] = v
            Sounds.play(v, volume: c.settings.notificationsVolume)
        })
    }
}

struct LaunchPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Launch", onBack: nav.back) {
            SettingsSection {
                ToggleRow(title: "Launch at Login", isOn: $c.settings.launchAtLogin)
                ToggleRow(title: "Show Window at Launch", isOn: $c.settings.showWindowAtLaunch)
                ToggleRow(title: "Reset Cycle at Launch", isOn: $c.settings.resetCycleAtLaunch)
                ToggleRow(title: "Start Timer at Launch", isOn: $c.settings.startTimerAtLaunch)
            }
        }
    }
}

struct AppearancePage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Appearance", onBack: nav.back) {
            SettingsSection {
                SelectionRow(title: "Appearance", selection: $c.settings.appearance, options: AppearanceMode.allCases) { $0.title }
                StandardRow(title: "Colours", icon: .palette) { nav.push(.colors) }
            }

            SettingsSection(title: "Menu bar",
                            footer: "OpenDoro lives in the menu bar, without a Dock icon. If you can't see the timer, the menu bar may be full: hold ⌘ and drag icons to make room.") {
                SelectionRow(title: "Menu Bar Icon", selection: $c.settings.menuBarIconStyle, options: MenuBarIconStyle.allCases) { $0.title }
                SelectionRow(title: "Menu Bar Colour", selection: $c.settings.menuBarColoring, options: MenuBarColoring.allCases) { $0.title }
                ToggleRow(title: "Show Tag in Menu Bar", isOn: $c.settings.labelInMenuBarIcon)
            }

            SettingsSection(title: "Full-screen break") {
                SelectionRow(title: "Background", selection: $c.settings.colors.breakBackground, options: BreakBackground.allCases) { $0.title }
                SelectionRow(title: "Palette", selection: $c.settings.colors.breakScreen, options: BreakScreenPalette.allCases) { $0.title }
                ToggleRow(title: "Fullscreen at Start of Break", isOn: $c.settings.fullscreenAtStartOfBreak)
            }

            SettingsSection(title: "Window",
                            footer: "On top, the window stays open over other apps, on every desktop, until you press Esc, click × or click the menu bar icon.") {
                ToggleRow(title: "Hide Window When Timer Starts", isOn: $c.settings.hideWindowOnTimerStart)
                ToggleRow(title: "Keep Window on Top", isOn: $c.settings.keepWindowOnTop)
            }
        }
    }
}

struct TickingPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Ticking Sound", onBack: nav.back) {
            SettingsSection(footer: "A soft tick during a running session can help you stay focused.") {
                ToggleRow(title: "Ticking Sound", isOn: $c.settings.enableTickingSound)
                SliderRow(title: "Volume", value: $c.settings.tickingVolume)
            }
        }
    }
}

// MARK: - Custom durations

struct CustomDurationsPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Custom Durations", onBack: nav.back) {
            SettingsSection(footer: "Any length from 1 to 90 minutes.") {
                stepper("Session", .focus)
                stepper("Break", .shortBreak)
                stepper("Long Break", .longBreak)
            }
        }
    }

    private func stepper(_ title: String, _ p: Phase) -> some View {
        MinutesRow(title: title, minutes: Binding(get: { c.durations.minutes(for: p) }, set: { c.setDuration(minutes: $0, for: p) }))
    }
}

// MARK: - Calendar

struct CalendarPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav
    @StateObject private var denied = Local(false)

    var body: some View {
        let cals = CalendarSync.shared.calendars
        let name = cals.first { $0.calendarIdentifier == c.settings.calendarIdentifier }?.title
            ?? CalendarSync.shared.store.defaultCalendarForNewEvents?.title ?? "Calendar"
        DetailPage(title: "Calendar", onBack: nav.back) {
            SettingsSection(footer: c.settings.syncWithCalendar ? "Completed sessions are saved to “\(name)”." : "Add each completed session to your calendar.") {
                ToggleRow(title: "Sync to Calendar", icon: .calendarAdd, isOn: Binding(get: { c.settings.syncWithCalendar }, set: { on in
                    guard on else { c.settings.syncWithCalendar = false; return }
                    CalendarSync.shared.requestAccess { ok in
                        c.settings.syncWithCalendar = ok
                        denied.value = !ok
                    }
                }))
                if c.settings.syncWithCalendar, !cals.isEmpty {
                    SelectionRow(title: "Calendar", icon: .calendar,
                                 selection: Binding(get: { c.settings.calendarIdentifier ?? CalendarSync.shared.store.defaultCalendarForNewEvents?.calendarIdentifier ?? "" },
                                                    set: { c.settings.calendarIdentifier = $0 }),
                                 options: cals.map(\.calendarIdentifier)) { id in cals.first { $0.calendarIdentifier == id }?.title ?? id }
                }
            }
            if denied.value {
                Text("OpenDoro needs full calendar access. Open System Settings → Privacy & Security → Calendars to allow it.")
                    .font(.system(size: 11)).foregroundStyle(.red)
            }
        }
    }
}

// MARK: - Info pages

struct HowItWorksPage: View {
    @ObservedObject var nav: SettingsNav
    var body: some View {
        DetailPage(title: "How It Works", onBack: nav.back) {
            ForEach(Array(Self.steps.enumerated()), id: \.offset) { i, s in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)").font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 24, height: 24).background(Circle().fill(Theme.accent))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s.0).font(.system(size: 13, weight: .semibold))
                        Text(s.1).font(.system(size: 12)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }
    static let steps: [(String, String)] = [
        ("Pick one task", "Choose a tag for it: from the chip above the time, with T, or from any app with the Choose Tag shortcut (⌃⌥T by default)."),
        ("Start and get back to work", "Press the Start or Stop shortcut (⌃⌥P by default) from any app, or Space in the window. Stop keeps your remaining time if you're interrupted."),
        ("Take a short break", "Step away for a few minutes. Breaks are part of the method, not a reward."),
        ("Repeat the cycle", "After a set number of sessions (4 by default) you get a long break."),
        ("Review your progress", "Statistics (the chart button, or ⌘2) shows your sessions by day, week, month and year, plus your streak."),
    ]
}

struct AutomationPage: View {
    @ObservedObject var nav: SettingsNav
    var body: some View {
        DetailPage(title: "Automation", onBack: nav.back) {
            Text("Control OpenDoro from AppleScript, Shortcuts (“Run AppleScript”) or a URL.").font(.system(size: 12)).foregroundStyle(.secondary)
            SettingsSection(title: "AppleScript") {
                code("""
                tell application "OpenDoro"
                    setTag "Work"
                    setDuration 50 for "session"
                    start
                    getTime
                end tell
                """)
            }
            SettingsSection(title: "Commands", footer: "getTimerStatus returns phase, state, remaining time and cycle position in one line.") {
                code("start · stop · skip · previous · reset · show · hide\ngetPhase · getState · getTime · getTimerStatus\nsetDuration · getDuration\nsetTag · getTag · getAllTags")
            }
            SettingsSection(title: "URL scheme") {
                code("opendoro://start   opendoro://stop   opendoro://toggle\nopendoro://skip    opendoro://reset  opendoro://show\nopendoro://tag?name=Work\nopendoro://duration?minutes=50&phase=session")
            }
        }
    }
    private func code(_ s: String) -> some View {
        Text(s).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }
}

/// About OpenDoro, after Flow's: the icon with a soft glow, the name and tagline, links, what the
/// app is, and the small print.
struct AboutPage: View {
    @ObservedObject var nav: SettingsNav
    private var version: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "development build" }

    var body: some View {
        DetailPage(title: "About", onBack: nav.back) {
            VStack(spacing: 4) {
                AppIconView(tile: 92)
                    .shadow(color: Theme.accent.opacity(0.5), radius: 26, y: 8)
                    .padding(.bottom, 14)
                Text("OpenDoro").font(.system(size: 26, weight: .bold))
                Text("Focus from the keyboard.").font(.system(size: 14)).foregroundStyle(.secondary)
                Text("Version \(version)").font(.system(size: 12)).foregroundStyle(.tertiary).padding(.top, 2)
                HStack(spacing: 28) {
                    LinkCircle(title: "GitHub", icon: .code, url: AppLinks.repository)
                    LinkCircle(title: "Report an Issue", icon: .bug, url: AppLinks.issues)
                }
                .padding(.top, 16)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 8)

            Text("OpenDoro is a free, open-source Pomodoro timer for the menu bar, made to be used from the keyboard. It needs no account and sends nothing anywhere: no telemetry, no analytics. Your settings and history stay on this Mac.")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)

            SettingsSection {
                StandardRow(title: "Data Folder", icon: .folder, chevron: false) { NSWorkspace.shared.open(Store.directory) }
                StandardRow(title: "Licence", description: "Icons are Apple’s SF Symbols.", value: "MIT", icon: .fileText, chevron: false) {
                    NSWorkspace.shared.open(AppLinks.license)
                }
            }

            VStack(spacing: 4) {
                Text("Copyright © 2026 OpenDoro contributors. MIT License.")
                Text("OpenDoro is an independent app. It isn't affiliated with Flow (Yugen GmbH) or Raycast.")
            }
            .font(.system(size: 11))
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity)
        }
    }
}

/// A round glass button with its name under it, opening a web page.
private struct LinkCircle: View {
    let title: String
    let icon: Icon
    let url: URL

    var body: some View {
        Button { NSWorkspace.shared.open(url) } label: {
            VStack(spacing: 6) {
                IconView(icon, size: 20, weight: 1.6)
                    .frame(width: 46, height: 46)
                    .glassCircle(fallbackFill: Color.primary.opacity(0.07))
                Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(url.absoluteString)
    }
}
