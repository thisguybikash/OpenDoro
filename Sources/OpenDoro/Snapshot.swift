import AppKit
import SwiftUI

/// `OpenDoro --snapshot <dir>`: drives the real TimerController through a short cycle
/// (1 "minute" = 3 s) and renders the actual views to PNGs. Data goes to a throwaway
/// folder, so real settings and history are untouched. Exits non-zero on failure.
@MainActor
enum Snapshot {
    static func run(dir: String) -> Bool {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("opendoro-snapshot-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        Store.directory = tmp
        defer { try? FileManager.default.removeItem(at: tmp) }
        let out = URL(fileURLWithPath: dir)
        try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

        var ok = true
        func check(_ c: Bool, _ m: String) { print(c ? "ok  " : "FAIL:", m); if !c { ok = false } }
        func wait(_ s: TimeInterval) { RunLoop.main.run(until: Date().addingTimeInterval(s)) }

        let c = TimerController.shared
        let mainSize = NSSize(width: 460, height: 600)   // the main window's starting size
        c.secondsPerMinute = 3
        c.settings.sessionCompleteSound = "None"
        c.settings.breakCompleteSound = "None"
        c.settings.durations.focusMinutes = 1
        c.settings.durations.shortBreakMinutes = 1
        c.settings.durations.startBreakAutomatically = true

        // Cycle and session behaviour
        check(c.state == .pending && c.phase == .focus && c.cycleProgress == 1, "starts pending on session 1 of 4")
        check(c.progress == 0 && c.willCompleteAt == nil, "before Start the ring is full and there's no end time")
        render(MainView(c: c, route: MainRoute()), "01-main-pending", out, size: mainSize)
        // A 90-minute session shows hours ("1:30:00"), set smaller to stay inside the ring.
        c.secondsPerMinute = 60; c.settings.durations.focusMinutes = 90
        check(formatTime(c.remaining) == "1:30:00", "a 90-minute session shows 1:30:00")
        render(MainView(c: c, route: MainRoute()), "31-main-hours", out, size: mainSize)
        c.secondsPerMinute = 3; c.settings.durations.focusMinutes = 1
        c.setTitle("Write the quarterly report")
        c.start()
        check(c.state == .running && c.phase == .focus, "session running")
        check(formatTime(c.remaining) == formatTime(c.plannedSeconds), "a session that has just started shows its full length")
        wait(1)
        render(MainView(c: c, route: MainRoute()), "02-main-running", out, size: mainSize)

        c.stop()
        let frozen = c.remaining
        wait(1.1)
        c.objectWillChange.send()
        check(c.state == .paused && abs(c.session!.remaining() - frozen) < 0.01, "stop keeps remaining time")
        check(c.progress > 0 && c.progress < 1 && c.willCompleteAt == nil, "a stopped timer shows how much is left, and no end time")
        render(MainView(c: c, route: MainRoute()), "29-main-paused", out, size: mainSize)
        c.start()
        check(c.state == .running && c.session!.interruptions.count == 1, "resume records one interruption")
        check(abs(c.remaining - frozen) < 0.05, "resuming shows the time left, not a second more")

        wait(frozen + 0.8)
        let done = c.records.last
        check(done?.phase == .focus && done?.completed == true, "session completed and recorded")
        check(done?.title == "Write the quarterly report" && c.label == "Short Break", "record keeps the session's title")
        check((done?.focusedSeconds ?? 0) > 2.5 && (done?.focusedSeconds ?? 0) < 3.5, "stopped time excluded from focus time")
        check(c.phase == .shortBreak && c.state == .running, "short break auto-started")
        render(MainView(c: c, route: MainRoute()), "03-main-break", out, size: mainSize)
        if let p = Toast.panel?.contentView { renderView(p, "04-toast-completed", out) }
        render(FullscreenBreakView(c: c), "05-fullscreen-break", out, size: NSSize(width: 960, height: 600))

        c.skip()
        check(c.phase == .focus && c.state == .running && c.position.step == 2, "skip break starts the next session")
        check(c.records.last?.completed == false && c.records.last?.phase == .shortBreak && c.records.last?.title == nil,
              "skipped break recorded as incomplete, without a title")

        c.settings.enableCommitmentMode = true
        c.stop(); c.skip(); c.restartCycle()
        check(c.state == .running && c.position.step == 2, "Commitment Mode blocks stop, skip and restart")
        render(MainView(c: c, route: MainRoute()), "30-main-commitment", out, size: mainSize)
        c.settings.enableCommitmentMode = false
        c.restartCycle()
        check(c.state == .pending && c.position.step == 0, "restart cycle returns to session 1")

        // New sessions, presets and recents
        let work = c.tags[0], study = c.tags[2]
        var d50 = c.settings.durations; d50.focusMinutes = 50; d50.cycle = 2
        check(c.startNew(title: "Deep work", tagID: work.id, durations: d50, saveAsPreset: true), "start a new session")
        check(c.state == .running && c.position.step == 0 && c.label == "Deep work" && c.selectedTag == work
              && c.durations.focusMinutes == 50 && c.cycleLength == 2, "a new session uses its title, tag and durations")
        check(c.pinnedPresets.map { $0.name(tags: c.tags) } == ["Deep work"] && c.recentPresets.isEmpty, "saved as a preset")
        c.setDuration(minutes: 45, for: .focus)
        check(c.pinnedPresets.first?.durations.focusMinutes == 45 && c.settings.durations.focusMinutes == 1
              && abs(c.session!.totalDuration - 45 * c.secondsPerMinute) < 0.01, "changing durations updates the preset in use, not the defaults")
        let deepID = c.pinnedPresets[0].id
        c.settings.enableCommitmentMode = true
        check(!c.startNew(title: "Other", tagID: nil, durations: d50) && c.label == "Deep work", "Commitment Mode blocks starting something else")
        c.settings.enableCommitmentMode = false
        c.restartCycle()
        c.startNew(title: " Report ", tagID: study.id, durations: d50)
        let reportID = c.setup.presetID
        check(c.recentPresets.map(\.id) == [reportID] && c.recentPresets.first?.title == "Report" && c.label == "Report",
              "a titled session goes to Recents")
        c.restartCycle()
        c.startNew(title: "Report", tagID: study.id, durations: d50)
        check(c.recentPresets.count == 1 && c.setup.presetID == reportID, "starting the same session again reuses its recent")
        for i in 1...7 { c.restartCycle(); c.startNew(title: "Task \(i)", tagID: nil, durations: d50) }
        check(c.recentPresets.count == Preset.maxRecents && c.recentPresets.first?.title == "Task 7"
              && !c.recentPresets.contains { $0.id == reportID }, "Recents keeps the newest six")
        c.restartCycle()
        c.startNew(title: nil, tagID: work.id, durations: c.settings.durations)
        check(c.setup == SessionSetup(title: nil, tagID: work.id, presetID: nil) && c.label == "Work" && c.recentPresets.count == 6,
              "a plain tag session isn't remembered and shows its tag")
        c.restartCycle()
        check(c.startPreset(deepID) && c.state == .running && c.label == "Deep work" && c.durations.focusMinutes == 45, "start a preset")
        c.restartCycle()

        // The session menu: a preset starts when idle and switches a session in progress
        c.choosePreset(deepID)
        let inProgress = c.session?.id
        check(c.state == .running && c.label == "Deep work", "choosing a preset while idle starts it")
        let task7 = c.recentPresets[0].id
        c.choosePreset(task7)
        check(c.session?.id == inProgress && c.state == .running && c.setup.presetID == task7 && c.label == "Task 7",
              "choosing one while a session runs switches it without restarting")
        c.restartCycle()
        c.selectPreset(deepID)
        render(MainView(c: c, route: MainRoute()), "18-main-preset", out, size: mainSize)
        // New Session is a sheet over the window, drawn here at its size in the starting window.
        let sheetSize = NSSize(width: NewSessionPage.sheetWidth, height: mainSize.height - 20)
        render(NewSessionPage(c: c, onDone: {}), "19-new-session", out, size: sheetSize)
        c.start()
        render(NewSessionPage(c: c, onDone: {}), "20-new-session-in-progress", out, size: sheetSize)
        // With a session in progress the list's rows switch it; the one in use has no button.
        render(MainView(c: c, route: MainRoute()), "32-main-presets-in-progress", out, size: mainSize)
        c.settings.enableCommitmentMode = true
        let held = c.setup
        c.choosePreset(c.recentPresets[1].id)
        check(c.setup == held, "Commitment Mode keeps the list from switching the session")
        render(MainView(c: c, route: MainRoute()), "33-main-presets-commitment", out, size: mainSize)
        c.settings.enableCommitmentMode = false
        c.restartCycle()

        // Switching between presets and tags
        c.selectPreset(deepID)
        check(c.state == .pending && c.setup == SessionSetup(title: "Deep work", tagID: work.id, presetID: deepID), "select a preset without starting it")
        c.selectTag(study.id)
        check(c.setup == SessionSetup(title: nil, tagID: study.id, presetID: nil) && c.durations.focusMinutes == 1 && c.label == "Study",
              "picking a tag leaves the preset and its title")
        c.setTitle("Reading")
        c.selectTag(work.id)
        check(c.label == "Reading" && c.selectedTag == work, "a title typed by hand stays when the tag changes")
        c.unpinPreset(deepID)
        check(c.pinnedPresets.isEmpty && c.recentPresets.first?.id == deepID && c.recentPresets.count == Preset.maxRecents,
              "unpinning makes it the newest recent")
        c.pinPreset(deepID)
        c.selectPreset(deepID)
        var renamed = c.activePreset!; renamed.title = "Deep focus"; renamed.tagID = study.id
        c.updatePreset(renamed)
        check(c.label == "Deep focus" && c.selectedTag == study, "editing the preset in use updates the session")
        c.deleteTag(study.id)
        check(c.selectedTag == nil && c.activePreset?.tagID == nil && c.label == "Deep focus", "deleting a tag removes it from presets")
        c.deletePreset(deepID)
        check(c.setup == SessionSetup(title: "Deep focus", tagID: nil, presetID: nil) && c.durations.focusMinutes == 1,
              "deleting the preset in use keeps the title and returns to the default durations")
        c.tags.insert(study, at: 2)
        c.selectTag(c.tags.first?.id)

        // Settings screens
        c.settings.durations.focusMinutes = 25
        c.settings.durations.shortBreakMinutes = 5
        c.settings.enableWebBlocking = true
        c.settings.blockedAppBundleIDs = ["com.apple.MobileSMS", "com.apple.Music"]
        c.settings.enableAppBlocking = true
        c.selectTag(nil)
        c.setTitle(nil)
        let size = NSSize(width: 480, height: 900)
        let nav = SettingsNav.shared
        nav.path = []; render(SettingsView(c: c), "06-settings", out, size: size)
        nav.path = [.general]; render(SettingsView(c: c), "07-settings-general", out, size: NSSize(width: 480, height: 1280))
        nav.path = [.blocker]; render(BlockerPage(c: c, nav: nav), "08-blocker-apps", out, size: NSSize(width: 480, height: 520))
        render(BlockerPage(c: c, nav: nav, initialTab: "Web"), "09-blocker-web", out, size: size)
        nav.path = [.tags]; render(SettingsView(c: c), "10-tags", out, size: NSSize(width: 480, height: 420))
        nav.path = [.tagEdit(c.tags[0].id)]; render(SettingsView(c: c), "11-tag-edit", out, size: NSSize(width: 480, height: 420))
        nav.path = [.shortcuts]; render(SettingsView(c: c), "12-shortcuts", out, size: NSSize(width: 480, height: 560))
        nav.path = [.customDurations]; render(SettingsView(c: c), "13-custom-durations", out, size: NSSize(width: 480, height: 360))
        nav.path = []

        // Settings → Presets
        let addedID = c.addPreset()
        check(c.pinnedPresets.last?.id == addedID && c.presets.preset(addedID)?.title == "New Preset"
              && c.presets.preset(addedID)?.durations == c.settings.durations && c.activePreset == nil,
              "adding a preset puts one with the default durations at the end, without using it")
        var deepWork = c.presets.preset(addedID)!
        deepWork.title = "Deep work"; deepWork.tagID = c.tags[0].id; deepWork.durations.focusMinutes = 50
        c.updatePreset(deepWork)
        let tagOnlyID = c.addPreset()
        var tagOnly = c.presets.preset(tagOnlyID)!
        tagOnly.title = nil; tagOnly.tagID = c.tags[1].id; tagOnly.durations.focusMinutes = 45
        c.updatePreset(tagOnly)
        check(c.presets.preset(tagOnlyID)?.name(tags: c.tags) == c.tags[1].title, "an untitled preset is named after its tag")
        c.movePreset(tagOnlyID, by: -1)
        check(c.pinnedPresets.map(\.id) == [tagOnlyID, addedID], "presets can be reordered")
        let recentCount = c.recentPresets.count
        let pinnedRecent = c.recentPresets[0].id
        c.pinPreset(pinnedRecent)
        check(c.pinnedPresets.last?.id == pinnedRecent && c.recentPresets.count == recentCount - 1, "a recent can be saved as a preset")
        c.selectPreset(addedID)
        nav.path = []; render(SettingsView(c: c), "21-settings-preset-banner", out, size: NSSize(width: 480, height: 420))
        nav.path = [.presets]; render(SettingsView(c: c), "22-presets", out, size: NSSize(width: 480, height: 760))
        nav.path = [.presets, .presetEdit(addedID)]
        render(SettingsView(c: c), "23-preset-edit", out, size: NSSize(width: 480, height: 700))
        nav.path = [.presets, .presetEdit(c.recentPresets[0].id)]
        render(SettingsView(c: c), "24-recent-edit", out, size: NSSize(width: 480, height: 780))
        nav.path = [.howItWorks]; render(SettingsView(c: c), "25-how-it-works", out, size: NSSize(width: 480, height: 460))
        nav.path = [.automation]; render(SettingsView(c: c), "26-automation", out, size: NSSize(width: 480, height: 600))
        // The other two tabs of the main window.
        let statsTab = MainRoute(); statsTab.tab = .statistics
        render(MainView(c: c, route: statsTab), "27-tab-statistics", out, size: mainSize)
        let settingsTab = MainRoute(); settingsTab.tab = .settings
        nav.path = []; render(MainView(c: c, route: settingsTab), "28-tab-settings", out, size: mainSize)
        nav.path = []
        c.selectTag(nil)

        // Statistics with a few weeks of sample history
        let cal = Calendar.current
        for d in 0..<40 where d % 4 != 3 {
            for k in 0..<(1 + (d * 7) % 4) {
                let start = cal.date(byAdding: .day, value: -d, to: Date())!.addingTimeInterval(TimeInterval(-3600 * (k + 1)))
                c.addRecord(SessionRecord(phase: .focus, title: ["Report", "Design review", "Reading"][k % 3], tagID: c.tags[k % 3].id,
                                          startedAt: start, endedAt: start.addingTimeInterval(1500),
                                          plannedSeconds: 1500, focusedSeconds: 1500, completed: true))
            }
        }
        render(StatisticsView(c: c), "14-statistics", out, size: NSSize(width: 460, height: 1000))
        render(MiniView(c: c), "15-mini", out)
        renderPills(out)
        render(GlowView(color: Color(nsColor: Theme.accentGlowNS)).background(Color(white: 0.92)), "17-glow", out, size: NSSize(width: 900, height: 560))
        check(c.settings.menuBarIconStyle == .pill && c.settings.glowScreenEdgesOnCompletion, "pill timer and glow are on by default")
        check(Streaks.compute(days: c.records.filter { $0.completed && $0.phase == .focus }.map(\.endedAt)).current >= 30, "streak counts sample history")
        check(StatsMath.csv(c.records, tags: c.tags).hasPrefix("Type,Title,Tag,Started"), "CSV export has header")

        // Automation
        Automation.handle(URL(string: "opendoro://title?text=From%20URL")!)
        Automation.handle(URL(string: "opendoro://duration?minutes=45&phase=flow")!)
        check(c.setup.title == "From URL" && c.label == "From URL" && c.durations.focusMinutes == 45, "URL scheme sets title and duration")
        Automation.setTag(c, "work")
        check(c.selectedTag?.title == "Work", "tag selection by title")
        check(Automation.phase("session") == .focus && Automation.phase("flow") == .focus && Automation.phase("Short_Break") == .shortBreak,
              "phase names, with flow still accepted from old scripts")
        check(Automation.preset(c, named: " deep WORK ")?.id == addedID, "presets are found by name, ignoring case")
        Automation.handle(URL(string: "opendoro://preset?name=Deep%20work")!)
        check(c.setup.presetID == addedID && c.state == .running && c.label == "Deep work" && c.phase.title.lowercased() == "session",
              "the preset URL starts a preset by name; getPhase says session")
        let running = c.session?.id
        check(Automation.startPreset(c, "Deep work") == nil && c.session?.id == running && c.state == .running,
              "starting the preset that's already running leaves it running")
        check(Automation.startPreset(c, "No such preset")?.code == -1728 && c.session?.id == running,
              "an unknown preset name is an error and changes nothing")
        c.restartCycle()

        print("Snapshots in \(out.path)")
        return ok
    }

    private static func render<V: View>(_ v: V, _ name: String, _ dir: URL, size: NSSize? = nil) {
        let host = NSHostingView(rootView: v)
        host.appearance = NSAppearance(named: .aqua)
        let s = size ?? host.fittingSize
        let win = NSWindow(contentRect: NSRect(origin: .zero, size: s), styleMask: [.borderless], backing: .buffered, defer: false)
        win.contentView = host
        host.frame = NSRect(origin: .zero, size: s)
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        renderView(host, name, dir)
    }

    /// Menu-bar pills on light and dark bars: running, stopped, break.
    private static func renderPills(_ dir: URL) {
        let pills = [StatusItemController.pillImage(time: "24:59", filled: true, tint: nil),
                     StatusItemController.pillImage(time: "12:30", filled: false, tint: nil),
                     StatusItemController.pillImage(time: "04:12", filled: true, tint: Theme.breakNS)]
        let w: CGFloat = 220, h: CGFloat = 60
        let img = NSImage(size: NSSize(width: w, height: h), flipped: false) { r in
            for (row, (bg, fg)) in [(NSColor(white: 0.96, alpha: 1), NSColor.black), (NSColor(white: 0.15, alpha: 1), NSColor.white)].enumerated() {
                bg.setFill(); NSRect(x: 0, y: CGFloat(1 - row) * 30, width: w, height: 30).fill()
                var x: CGFloat = 10
                for p in pills {
                    let shown = p.isTemplate ? p.tinted(fg) : p
                    shown.draw(in: NSRect(x: x, y: CGFloat(1 - row) * 30 + 6.5, width: p.size.width, height: p.size.height))
                    x += p.size.width + 10
                }
            }
            return true
        }
        if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("16-menubar-pills.png"))
        }
    }

    private static func renderView(_ view: NSView, _ name: String, _ dir: URL) {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
    }
}
