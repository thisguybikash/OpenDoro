import AppKit
import SwiftUI

enum SettingsPage: Hashable {
    case general, customDurations, presets, presetEdit(UUID), tags, tagEdit(UUID), blocker, calendar, shortcuts, howItWorks,
         automation, about
}

@MainActor
final class SettingsNav: ObservableObject {
    static let shared = SettingsNav()
    @Published var path: [SettingsPage] = []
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
            case .general: GeneralSettings(c: c, nav: nav)
            case .customDurations: CustomDurationsPage(c: c, nav: nav)
            case .presets: PresetsPage(c: c, nav: nav)
            case .presetEdit(let id): PresetEditPage(c: c, nav: nav, presetID: id)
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
        .tint(Theme.accent)
        .frame(minWidth: 440, minHeight: 460)
    }
}

// MARK: - Root

struct SettingsRoot: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Settings") {
            HStack(spacing: 12) {
                Image(systemName: "timer").font(.system(size: 22, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(RoundedRectangle(cornerRadius: 11).fill(Theme.accent))
                VStack(alignment: .leading, spacing: 2) {
                    Text("OpenDoro").font(.system(size: 15, weight: .semibold))
                    Text("Every feature unlocked. No account, no subscription.").font(.system(size: 12)).foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)

            if let p = c.activePreset {
                let tint = c.selectedTag?.color ?? Theme.accent
                Button { nav.push(.presetEdit(p.id)) } label: {
                    HStack {
                        Image(systemName: "slider.horizontal.3").foregroundStyle(tint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(p.pinned ? "Preset active" : "Recent session active").font(.system(size: 12, weight: .semibold))
                            Text("Durations below come from “\(p.name(tags: c.tags))”. Changes here update it.")
                                .font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(10)
                    .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.12)))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Edit “\(p.name(tags: c.tags))”")
            }

            SettingsSection(title: "Sessions") {
                durationRow("Session Duration", .focus, icon: "brain.head.profile")
                durationRow("Short Break", .shortBreak, icon: "cup.and.saucer")
                durationRow("Long Break", .longBreak, icon: "sofa")
                StandardRow(title: "Custom Durations", value: nil, systemImage: "slider.horizontal.3") { nav.push(.customDurations) }
                SelectionRow(title: "Cycle", systemImage: "arrow.triangle.2.circlepath",
                             selection: Binding(get: { c.durations.cycle }, set: { c.setCycle($0) }),
                             options: Array(1...10)) { "\($0) \($0 == 1 ? "Session" : "Sessions")" }
                ToggleRow(title: "Start Breaks Automatically", systemImage: "play.circle", isOn: autoBinding(\.startBreakAutomatically))
                ToggleRow(title: "Start Sessions Automatically", systemImage: "forward.circle", isOn: autoBinding(\.startSessionsAutomatically))
            }

            SettingsSection(title: "Focus") {
                StandardRow(title: "Presets", value: "\(c.pinnedPresets.count)", systemImage: "bookmark") { nav.push(.presets) }
                StandardRow(title: "Tags", value: "\(c.tags.count)", systemImage: "tag") { nav.push(.tags) }
                StandardRow(title: "App & Web Blocker", value: blockerSummary, systemImage: "hand.raised") { nav.push(.blocker) }
                ToggleRow(title: "Commitment Mode", description: "When enabled, you can't stop, skip or restart a running session.",
                          systemImage: "lock", isOn: $c.settings.enableCommitmentMode)
                StandardRow(title: "Calendar", value: c.settings.syncWithCalendar ? "On" : "Off", systemImage: "calendar") { nav.push(.calendar) }
            }

            SettingsSection(title: "Settings") {
                StandardRow(title: "General", systemImage: "gearshape") { nav.push(.general) }
                StandardRow(title: "Keyboard Shortcuts", systemImage: "keyboard") { nav.push(.shortcuts) }
            }

            SettingsSection(title: "About") {
                StandardRow(title: "How It Works", systemImage: "questionmark.circle") { nav.push(.howItWorks) }
                StandardRow(title: "Automation", systemImage: "applescript") { nav.push(.automation) }
                StandardRow(title: "About OpenDoro", systemImage: "info.circle") { nav.push(.about) }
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

    private func durationRow(_ title: String, _ p: Phase, icon: String) -> some View {
        let current = c.durations.minutes(for: p)
        var options = DurationConfig.presetMinutes[p] ?? []
        if !options.contains(current) { options.append(current); options.sort() }
        return SelectionRow(title: title, systemImage: icon,
                            selection: Binding(get: { c.durations.minutes(for: p) }, set: { c.setDuration(minutes: $0, for: p) }),
                            options: options) { "\($0) min" }
    }

    private func autoBinding(_ kp: WritableKeyPath<DurationConfig, Bool>) -> Binding<Bool> {
        Binding(get: { c.durations[keyPath: kp] }, set: { v in c.editDurations { $0[keyPath: kp] = v } })
    }
}

// MARK: - General

struct GeneralSettings: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "General", onBack: nav.back) {
            SettingsSection(title: "Launch") {
                ToggleRow(title: "Launch at Login", systemImage: "power", isOn: $c.settings.launchAtLogin)
                ToggleRow(title: "Show Window at Launch", systemImage: "macwindow", isOn: $c.settings.showWindowAtLaunch)
                ToggleRow(title: "Reset Cycle at Launch", systemImage: "arrow.counterclockwise", isOn: $c.settings.resetCycleAtLaunch)
                ToggleRow(title: "Start Timer at Launch", systemImage: "play", isOn: $c.settings.startTimerAtLaunch)
            }

            SettingsSection(title: "Appearance") {
                SelectionRow(title: "Appearance", systemImage: "circle.lefthalf.filled", selection: $c.settings.appearance,
                             options: AppearanceMode.allCases) { $0.title }
                ToggleRow(title: "Fullscreen at Start of Break", systemImage: "arrow.up.left.and.arrow.down.right", isOn: $c.settings.fullscreenAtStartOfBreak)
                ToggleRow(title: "Hide Window When Timer Starts", systemImage: "eye.slash", isOn: $c.settings.hideWindowOnTimerStart)
                ToggleRow(title: "Keep Window on Top", systemImage: "pin", isOn: $c.settings.keepWindowOnTop)
            }

            SettingsSection(title: "Menu Bar",
                            footer: "OpenDoro is a menu bar app without a Dock icon. If you can't see the timer, the menu bar may be full; hold ⌘ and drag icons to rearrange them.") {
                SelectionRow(title: "Menu Bar Icon", systemImage: "menubar.rectangle", selection: $c.settings.menuBarIconStyle,
                             options: MenuBarIconStyle.allCases) { $0.title }
                ToggleRow(title: "Show colored icon during break", systemImage: "paintpalette", isOn: $c.settings.coloredMenuBarIcon)
                ToggleRow(title: "Show session title in menu bar icon", systemImage: "textformat", isOn: $c.settings.labelInMenuBarIcon)
            }

            SettingsSection(title: "Notifications") {
                ToggleRow(title: "Notifications", description: "Show a notice when a session or break ends.", systemImage: "bell", isOn: $c.settings.allowNotifications)
                SelectionRow(title: "Session Complete", systemImage: "music.note", selection: soundBinding(\.sessionCompleteSound),
                             options: ["None"] + Sounds.names) { $0 }
                SelectionRow(title: "Break Complete", systemImage: "music.note", selection: soundBinding(\.breakCompleteSound),
                             options: ["None"] + Sounds.names) { $0 }
                SliderRow(title: "Notification Volume", systemImage: "speaker.wave.2", value: $c.settings.notificationsVolume)
                ToggleRow(title: "Show Motivational Quotes", description: "A new motivational quote appears in the notification after each session.",
                          systemImage: "quote.bubble", isOn: $c.settings.showMotivationalQuotes)
                ToggleRow(title: "Glow Screen Edges", description: "The edges of your screen glow briefly when a session or break ends.",
                          systemImage: "rectangle.dashed", isOn: $c.settings.glowScreenEdgesOnCompletion)
            }

            SettingsSection(title: "Metronome", footer: "A soft tick during a running session can help you stay focused.") {
                ToggleRow(title: "Enable Ticking Sound", systemImage: "metronome", isOn: $c.settings.enableTickingSound)
                SliderRow(title: "Ticking Volume", systemImage: "speaker.wave.1", value: $c.settings.tickingVolume)
            }
        }
    }

    private func soundBinding(_ kp: WritableKeyPath<AppSettings, String>) -> Binding<String> {
        Binding(get: { c.settings[keyPath: kp] }, set: { v in
            c.settings[keyPath: kp] = v
            Sounds.play(v, volume: c.settings.notificationsVolume)
        })
    }
}

// MARK: - Custom durations

struct CustomDurationsPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Custom Durations", onBack: nav.back) {
            SettingsSection(title: c.activePreset.map { "\($0.pinned ? "Preset" : "Recent"): \($0.name(tags: c.tags))" },
                            footer: "Set custom durations for your sessions and breaks (1–90 minutes).") {
                stepper("Session Duration", .focus)
                stepper("Short Break", .shortBreak)
                stepper("Long Break", .longBreak)
                HStack {
                    RowLabel(title: "Cycle", systemImage: "arrow.triangle.2.circlepath")
                    Spacer()
                    Stepper("\(c.durations.cycle) \(c.durations.cycle == 1 ? "Session" : "Sessions")", value: Binding(get: { c.durations.cycle }, set: { c.setCycle($0) }), in: 1...10)
                }
                .padding(.horizontal, 12).frame(minHeight: 40)
            }
        }
    }

    private func stepper(_ title: String, _ p: Phase) -> some View {
        HStack {
            RowLabel(title: title, systemImage: p == .focus ? "brain.head.profile" : "cup.and.saucer")
            Spacer()
            Stepper("\(c.durations.minutes(for: p)) min",
                    value: Binding(get: { c.durations.minutes(for: p) }, set: { c.setDuration(minutes: $0, for: p) }), in: 1...90)
        }
        .padding(.horizontal, 12).frame(minHeight: 40)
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
                ToggleRow(title: "Sync to Calendar", systemImage: "calendar.badge.plus", isOn: Binding(get: { c.settings.syncWithCalendar }, set: { on in
                    guard on else { c.settings.syncWithCalendar = false; return }
                    CalendarSync.shared.requestAccess { ok in
                        c.settings.syncWithCalendar = ok
                        denied.value = !ok
                    }
                }))
                if c.settings.syncWithCalendar, !cals.isEmpty {
                    SelectionRow(title: "Calendar", systemImage: "calendar",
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
        ("Pick one task", "Choose a tag, or a preset from the list under the timer, or start a New Session (⌘N or +) with a title, so you know exactly what this session is for."),
        ("Work for one session", "Focus until the timer ends. Stop keeps your remaining time if you're interrupted."),
        ("Take a short break", "Step away for a few minutes. Breaks are part of the method, not a reward."),
        ("Repeat the cycle", "After a set number of sessions (4 by default) you get a long break."),
        ("Review your progress", "The Statistics tab shows your sessions by day, week, month and year, plus your streak."),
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
                    start
                    setTitle "Write report"
                    setDuration 50 for "session"
                    getTime
                end tell
                """)
            }
            SettingsSection(title: "Commands", footer: "getTimerStatus returns phase, state, remaining time and cycle position in one line.") {
                code("start · stop · skip · previous · reset · show · hide\ngetPhase · getState · getTime · getTimerStatus\nsetTitle · getTitle · setDuration · getDuration\nsetTag · getTag · getAllTags\nstartPreset · getAllPresets")
            }
            SettingsSection(title: "URL scheme") {
                code("opendoro://start   opendoro://stop   opendoro://toggle\nopendoro://skip    opendoro://reset  opendoro://show\nopendoro://title?text=Deep%20work  opendoro://tag?name=Work\nopendoro://duration?minutes=50&phase=session\nopendoro://preset?name=Deep%20work")
            }
        }
    }
    private func code(_ s: String) -> some View {
        Text(s).font(.system(size: 11, design: .monospaced)).textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }
}

struct AboutPage: View {
    @ObservedObject var nav: SettingsNav
    var body: some View {
        DetailPage(title: "About OpenDoro", onBack: nav.back) {
            VStack(spacing: 6) {
                Image(systemName: "timer").font(.system(size: 30, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 64, height: 64).background(RoundedRectangle(cornerRadius: 15).fill(Theme.accent))
                Text("OpenDoro").font(.system(size: 17, weight: .semibold))
                Text("Version \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
            SettingsSection(footer: "OpenDoro is an independent app. It isn't affiliated with Flow or Yugen GmbH, or with Raycast.") {
                StandardRow(title: "Data folder", systemImage: "folder", chevron: false) { NSWorkspace.shared.open(Store.directory) }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("NOT AVAILABLE IN THIS BUILD").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
                Text("Timer Sync (iCloud), Apple Health, Widgets and Live Activity need Apple developer signing or platforms OpenDoro doesn't run on.")
                    .font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 12)
        }
    }
}
