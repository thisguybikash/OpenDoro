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
        let mainSize = NSSize(width: 380, height: 420)   // the main window on the timer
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
        let work = c.tags[0], study = c.tags[2]
        c.selectTag(work.id)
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
        check(done?.tagID == work.id && c.label == "Short Break", "the record keeps the session's tag; the break shows its name")
        check((done?.focusedSeconds ?? 0) > 2.5 && (done?.focusedSeconds ?? 0) < 3.5, "stopped time excluded from focus time")
        check(c.phase == .shortBreak && c.state == .running, "short break auto-started")
        render(MainView(c: c, route: MainRoute()), "03-main-break", out, size: mainSize)
        if let p = Toast.panel?.contentView { renderView(p, "04-toast-completed", out) }
        render(FullscreenBreakView(c: c), "05-fullscreen-break", out, size: NSSize(width: 960, height: 600))

        c.skip()
        check(c.phase == .focus && c.state == .running && c.position.step == 2, "skip break starts the next session")
        check(c.records.last?.completed == false && c.records.last?.phase == .shortBreak, "skipped break recorded as incomplete")

        c.settings.enableCommitmentMode = true
        c.stop(); c.skip(); c.restartCycle()
        check(c.state == .running && c.position.step == 2, "Commitment Mode blocks stop, skip and restart")
        render(MainView(c: c, route: MainRoute()), "30-main-commitment", out, size: mainSize)
        c.settings.enableCommitmentMode = false
        c.restartCycle()
        check(c.state == .pending && c.position.step == 0, "restart cycle returns to session 1")

        // Tags: a session is known by its tag
        check(c.label == "Session" || c.selectedTag != nil, "label follows the tag")
        c.selectTag(study.id)
        check(c.label == "Study" && c.state == .pending, "picking a tag names the session without starting it")
        c.start()
        let inProgress = c.session?.id
        c.selectTag(work.id)
        check(c.session?.id == inProgress && c.state == .running && c.label == "Work", "changing the tag keeps the session in progress")
        c.settings.enableCommitmentMode = true
        c.selectTag(nil)
        check(c.selectedTag == work, "Commitment Mode keeps the tag")
        c.settings.enableCommitmentMode = false
        c.selectTag(nil)
        check(c.label == "Session", "without a tag the session is just Session")
        c.selectTag(work.id)
        wait(c.remaining + 0.8)
        check(c.records.last?.phase == .focus && c.records.last?.tagID == work.id, "the session is recorded under its last tag")
        c.restartCycle()

        // Durations are global: changing them changes the session in progress
        c.start()
        c.setDuration(minutes: 2, for: .focus)
        check(abs(c.session!.totalDuration - 2 * c.secondsPerMinute) < 0.01 && c.settings.durations.focusMinutes == 2,
              "changing a duration updates the session in progress")
        c.setDuration(minutes: 1, for: .focus)

        // Reset: the toolbar's ↺, ⌘R and the shortcut
        c.next()
        check(c.canRestartCycle && c.position.step == 1, "something to reset")
        c.perform(.resetCycle)
        check(c.position.step == 0 && c.session == nil && !c.canRestartCycle, "reset goes back to session 1 and turns itself off")
        check(c.settings.enableGlobalHotkeys && c.settings.hideWindowOnTimerStart, "global shortcuts and hide-on-start are on for new installs")
        check(HotkeyAction.chooseTag.defaultCombo.display == "⌃⌥T", "Choose Tag has its own default shortcut")
        c.selectTag(work.id)
        render(MainView(c: c, route: MainRoute()), "18-main-tag", out, size: mainSize)
        c.settings.enableGlobalHotkeys = false
        render(MainView(c: c, route: MainRoute()), "19-main-shortcuts-off", out, size: mainSize)
        c.settings.enableGlobalHotkeys = true

        // Colours
        c.settings.colors.session = .custom("#0E7C66")
        check(Theme.colors.session == .custom("#0E7C66"), "the theme follows the settings")
        check(RGB.contrast(.white, Theme.palette(.focus).fillLight) >= 4.5, "a custom session colour still takes white labels")
        render(MainView(c: c, route: MainRoute()), "20-main-custom-colour", out, size: mainSize)
        c.settings.colors.shortBreak = .swatch(.amber)
        c.settings.colors.longBreak = .swatch(.blue)
        check(Theme.palette(.shortBreak) != Theme.palette(.longBreak), "short and long breaks can differ")
        let shortG = Theme.breakScreenGradient(for: .shortBreak), longG = Theme.breakScreenGradient(for: .longBreak)
        check(shortG.bottom != longG.bottom, "Match Break follows the break that's on")
        c.next()
        c.start()
        render(MainView(c: c, route: MainRoute()), "34-main-amber-break", out, size: mainSize)
        render(FullscreenBreakView(c: c), "35-fullscreen-match-amber", out, size: NSSize(width: 960, height: 600))
        c.settings.colors.breakScreen = .forest
        render(FullscreenBreakView(c: c), "36-fullscreen-forest", out, size: NSSize(width: 960, height: 600))
        SettingsNav.shared.path = [.colors]
        render(SettingsView(c: c), "37-colours", out, size: NSSize(width: 380, height: 1060))
        c.settings.colors = PhaseColors()
        check(Theme.palette(.focus).fillLight == RGB(hex: 0x7C3AED), "Reset to Defaults brings the violet back")
        render(SettingsView(c: c), "38-colours-default", out, size: NSSize(width: 380, height: 1060))
        SettingsNav.shared.path = []
        c.restartCycle()

        // Settings screens
        c.settings.durations.focusMinutes = 25
        c.settings.durations.shortBreakMinutes = 5
        c.settings.enableWebBlocking = true
        c.settings.blockedAppBundleIDs = ["com.apple.MobileSMS", "com.apple.Music"]
        c.settings.enableAppBlocking = true
        c.selectTag(nil)
        let size = NSSize(width: 380, height: 900)
        let nav = SettingsNav.shared
        nav.path = []; render(SettingsView(c: c), "06-settings", out, size: size)
        nav.path = [.appearance]; render(SettingsView(c: c), "07-settings-appearance", out, size: NSSize(width: 380, height: 760))
        nav.path = [.notifications]; render(SettingsView(c: c), "07b-settings-notifications", out, size: NSSize(width: 380, height: 460))
        nav.path = [.about]; render(SettingsView(c: c), "07c-about", out, size: NSSize(width: 380, height: 720))
        nav.path = [.blocker]; render(BlockerPage(c: c, nav: nav), "08-blocker-apps", out, size: NSSize(width: 380, height: 520))
        render(BlockerPage(c: c, nav: nav, initialTab: "Web"), "09-blocker-web", out, size: size)
        nav.path = [.tags]; render(SettingsView(c: c), "10-tags", out, size: NSSize(width: 380, height: 420))
        nav.path = [.tagEdit(c.tags[0].id)]; render(SettingsView(c: c), "11-tag-edit", out, size: NSSize(width: 380, height: 420))
        nav.path = [.shortcuts]; render(SettingsView(c: c), "12-shortcuts", out, size: NSSize(width: 380, height: 560))
        nav.path = [.customDurations]; render(SettingsView(c: c), "13-custom-durations", out, size: NSSize(width: 380, height: 360))
        nav.path = []

        nav.path = [.howItWorks]; render(SettingsView(c: c), "25-how-it-works", out, size: NSSize(width: 380, height: 460))
        nav.path = [.automation]; render(SettingsView(c: c), "26-automation", out, size: NSSize(width: 380, height: 600))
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
                c.addRecord(SessionRecord(phase: .focus, tagID: c.tags[k % 3].id,
                                          startedAt: start, endedAt: start.addingTimeInterval(1500),
                                          plannedSeconds: 1500, focusedSeconds: 1500, completed: true))
            }
        }
        render(StatisticsView(c: c), "14-statistics", out, size: NSSize(width: 380, height: 1000))
        renderPills(out)
        renderMenuBarStyles(out)
        renderDefaultPill(out)
        render(GlowView(color: Color(nsColor: Theme.glowNS(for: .focus))).background(Color(white: 0.92)), "17-glow", out, size: NSSize(width: 900, height: 560))
        check(c.settings.menuBarIconStyle == .pill && c.settings.glowScreenEdgesOnCompletion, "pill timer and glow are on by default")
        check(Streaks.compute(days: c.records.filter { $0.completed && $0.phase == .focus }.map(\.endedAt)).current >= 30, "streak counts sample history")
        check(StatsMath.csv(c.records, tags: c.tags).hasPrefix("Type,Tag,Started"), "CSV export has header, without titles")

        // Automation
        Automation.handle(URL(string: "opendoro://duration?minutes=45&phase=flow")!)
        check(c.durations.focusMinutes == 45, "URL scheme sets a duration")
        Automation.handle(URL(string: "opendoro://tag?name=study")!)
        check(c.selectedTag?.title == "Study", "URL scheme picks a tag by name, ignoring case")
        Automation.setTag(c, "work")
        check(c.selectedTag?.title == "Work", "tag selection by title")
        Automation.handle(URL(string: "opendoro://title?text=Ignored")!)
        check(c.label == "Work", "the old title URL does nothing")
        check(Automation.phase("session") == .focus && Automation.phase("flow") == .focus && Automation.phase("Short_Break") == .shortBreak,
              "phase names, with flow still accepted from old scripts")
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

    /// The Default icon at 2× on a dark navy menu bar, for comparing with Flow's: a session
    /// (running), the same before Start, and a break in the break's colour.
    private static func renderDefaultPill(_ dir: URL) {
        let bar = NSColor(srgbRed: 31 / 255, green: 39 / 255, blue: 75 / 255, alpha: 1)
        let dark = NSAppearance(named: .darkAqua)!
        let items = [MenuBarArt.pill(time: "14:42", active: true, tint: nil),
                     MenuBarArt.pill(time: "25:00", active: false, tint: nil),
                     MenuBarArt.pill(time: "04:35", active: true, tint: Theme.nsColor(for: .shortBreak))]
        let w: CGFloat = 200, h: CGFloat = 30
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 2), pixelsHigh: Int(h * 2), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: w, height: h)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        dark.performAsCurrentDrawingAppearance {
            bar.setFill(); NSRect(x: 0, y: 0, width: w, height: h).fill()
            var x: CGFloat = 8
            for im in items {
                let shown = im.isTemplate ? im.tinted(.white) : im
                shown.draw(in: NSRect(x: x, y: (h - im.size.height) / 2, width: im.size.width, height: im.size.height))
                x += im.size.width + 14
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("16c-menubar-default.png"))
    }

    /// Every menu bar style in every state, on a light and a dark menu bar, at 2×:
    /// before Start, running at 15% and 65%, paused, and a coloured break.
    private static func renderMenuBarStyles(_ dir: URL) {
        let states: [(String, TimerState, Double, String, Bool)] = [
            ("Ready", .pending, 0, "25:00", false), ("Running", .running, 0.15, "21:15", false),
            ("Running", .running, 0.65, "08:45", false), ("Paused", .paused, 0.4, "15:00", false),
            ("Break", .running, 0.4, "03:00", true)]
        let col: CGFloat = 130, row: CGFloat = 30, left: CGFloat = 92
        let w = left + col * CGFloat(states.count), h = row * CGFloat(MenuBarIconStyle.allCases.count) + 24
        // A light menu bar above a dark one.
        let sheet = NSImage(size: NSSize(width: w, height: h * 2), flipped: true) { _ in
            for (panel, (bg, fg)) in [(NSColor(white: 0.96, alpha: 1), NSColor.black), (NSColor(white: 0.13, alpha: 1), NSColor.white)].enumerated() {
                let oy = CGFloat(panel) * h
                bg.setFill(); NSRect(x: 0, y: oy, width: w, height: h).fill()
                for (j, st) in states.enumerated() {
                    (st.0 as NSString).draw(at: NSPoint(x: left + CGFloat(j) * col + 4, y: oy + 4),
                                           withAttributes: [.font: NSFont.systemFont(ofSize: 9), .foregroundColor: fg.withAlphaComponent(0.5)])
                }
                for (i, style) in MenuBarIconStyle.allCases.enumerated() {
                    let y = oy + 24 + CGFloat(i) * row
                    (style.title as NSString).draw(at: NSPoint(x: 8, y: y + 7),
                                                   withAttributes: [.font: NSFont.systemFont(ofSize: 11), .foregroundColor: fg.withAlphaComponent(0.6)])
                    for (j, st) in states.enumerated() {
                        let tint: NSColor? = st.4 ? Theme.nsColor(for: .shortBreak) : nil
                        let textTint: NSColor? = st.4 ? Theme.palette(.shortBreak).textNS : nil
                        let look = StatusItemController.look(style: style, state: st.1, progress: st.2, time: st.3, label: nil, tint: tint, textTint: textTint)
                        let title = NSMutableAttributedString(attributedString: look.title)
                        if textTint == nil { title.addAttribute(.foregroundColor, value: fg, range: NSRange(location: 0, length: title.length)) }
                        var x = left + CGFloat(j) * col + 4
                        let draw = { (im: NSImage) in
                            let shown = im.isTemplate ? im.tinted(fg) : im
                            shown.draw(in: NSRect(x: x, y: y + (row - im.size.height) / 2, width: im.size.width, height: im.size.height),
                                       from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
                            x += im.size.width
                        }
                        let ts = title.size()
                        if look.position == .imageTrailing {
                            title.draw(at: NSPoint(x: x, y: y + (row - ts.height) / 2)); x += ts.width
                            if let im = look.image { draw(im) }
                        } else {
                            if let im = look.image { draw(im) }
                            title.draw(at: NSPoint(x: x, y: y + (row - ts.height) / 2))
                        }
                    }
                }
            }
            return true
        }
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 2), pixelsHigh: Int(h * 4), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = sheet.size
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        sheet.draw(in: NSRect(origin: .zero, size: sheet.size))
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("16b-menubar-styles.png"))
    }

    /// The README's menu bar picture, at 2×: the Default icon running, before Start and on a
    /// break, on a light and a dark menu bar.
    private static func renderPills(_ dir: URL) {
        let w: CGFloat = 220, row: CGFloat = 30
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(w * 2), pixelsHigh: Int(row * 4), bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        rep.size = NSSize(width: w, height: row * 2)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        for (i, (bg, fg, name)) in [(NSColor(white: 0.93, alpha: 1), NSColor.black, NSAppearance.Name.aqua),
                                    (NSColor(white: 0.16, alpha: 1), NSColor.white, .darkAqua)].enumerated() {
            NSAppearance(named: name)!.performAsCurrentDrawingAppearance {
                let y = CGFloat(1 - i) * row
                bg.setFill(); NSRect(x: 0, y: y, width: w, height: row).fill()
                var x: CGFloat = 12
                for im in [MenuBarArt.pill(time: "18:03", active: true, tint: nil),
                           MenuBarArt.pill(time: "25:00", active: false, tint: nil),
                           MenuBarArt.pill(time: "04:12", active: true, tint: Theme.nsColor(for: .shortBreak))] {
                    let shown = im.isTemplate ? im.tinted(fg) : im
                    shown.draw(in: NSRect(x: x, y: y + (row - im.size.height) / 2, width: im.size.width, height: im.size.height))
                    x += im.size.width + 22
                }
            }
        }
        NSGraphicsContext.restoreGraphicsState()
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("16-menubar-pills.png"))
    }

    private static func renderView(_ view: NSView, _ name: String, _ dir: URL) {
        guard let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
    }
}
