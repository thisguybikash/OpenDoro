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
        c.secondsPerMinute = 3
        c.settings.flowCompleteSound = "None"
        c.settings.breakCompleteSound = "None"
        c.settings.durations.flowMinutes = 1
        c.settings.durations.shortBreakMinutes = 1
        c.settings.durations.startBreakAutomatically = true

        // Cycle and session behaviour
        check(c.state == .pending && c.phase == .flow && c.cycleProgress == 1, "starts pending on Flow 1 of 4")
        render(MainView(c: c, route: MainRoute()), "01-main-pending", out)
        c.title = "Write the quarterly report"
        c.start()
        check(c.state == .running && c.phase == .flow, "flow running")
        wait(1)
        render(MainView(c: c, route: MainRoute()), "02-main-running", out)

        c.stop()
        let frozen = c.remaining
        wait(1.1)
        c.objectWillChange.send()
        check(c.state == .paused && abs(c.session!.remaining() - frozen) < 0.01, "stop keeps remaining time")
        c.start()
        check(c.state == .running && c.session!.interruptions.count == 1, "resume records one interruption")

        wait(frozen + 0.8)
        let done = c.records.last
        check(done?.phase == .flow && done?.completed == true, "flow completed and recorded")
        check((done?.focusedSeconds ?? 0) > 2.5 && (done?.focusedSeconds ?? 0) < 3.5, "stopped time excluded from focus time")
        check(c.phase == .shortBreak && c.state == .running, "short break auto-started")
        render(MainView(c: c, route: MainRoute()), "03-main-break", out)
        if let p = Toast.panel?.contentView { renderView(p, "04-toast-completed", out) }
        render(FullscreenBreakView(c: c), "05-fullscreen-break", out, size: NSSize(width: 960, height: 600))

        c.skip()
        check(c.phase == .flow && c.state == .running && c.position.step == 2, "skip break starts the next Flow")
        check(c.records.last?.completed == false && c.records.last?.phase == .shortBreak, "skipped break recorded as incomplete")

        c.settings.enableCommitmentMode = true
        c.stop(); c.skip(); c.restartCycle()
        check(c.state == .running && c.position.step == 2, "Commitment Mode blocks stop, skip and restart")
        c.settings.enableCommitmentMode = false
        c.restartCycle()
        check(c.state == .pending && c.position.step == 0, "restart cycle returns to Flow 1")

        // Tag presets
        var deep = Tag(title: "Deep Work", colorHex: "3F7363")
        deep.usePreset = true
        deep.preset.flowMinutes = 50
        deep.preset.cycle = 2
        c.tags.append(deep)
        c.selectTag(deep.id)
        check(c.durations.flowMinutes == 50 && c.cycleLength == 2, "tag preset applies its durations")
        c.selectTag(nil)
        check(c.durations.flowMinutes == 1 && c.cycleLength == 4, "deselecting restores general durations")
        c.selectTag(c.tags.first?.id)

        // Settings screens
        c.settings.durations.flowMinutes = 25
        c.settings.durations.shortBreakMinutes = 5
        c.settings.enableWebBlocking = true
        c.settings.blockedAppBundleIDs = ["com.apple.MobileSMS", "com.apple.Music"]
        c.settings.enableAppBlocking = true
        c.selectTag(nil)
        c.title = ""
        let size = NSSize(width: 480, height: 900)
        let nav = SettingsNav.shared
        nav.path = []; render(SettingsView(c: c), "06-settings", out, size: size)
        nav.path = [.general]; render(SettingsView(c: c), "07-settings-general", out, size: NSSize(width: 480, height: 1280))
        nav.path = [.blocker]; render(BlockerPage(c: c, nav: nav), "08-blocker-apps", out, size: NSSize(width: 480, height: 520))
        render(BlockerPage(c: c, nav: nav, initialTab: "Web"), "09-blocker-web", out, size: size)
        nav.path = [.tags]; render(SettingsView(c: c), "10-tags", out, size: NSSize(width: 480, height: 420))
        nav.path = [.tagEdit(deep.id)]; render(SettingsView(c: c), "11-tag-preset", out, size: NSSize(width: 480, height: 640))
        nav.path = [.shortcuts]; render(SettingsView(c: c), "12-shortcuts", out, size: NSSize(width: 480, height: 560))
        nav.path = [.customDurations]; render(SettingsView(c: c), "13-custom-durations", out, size: NSSize(width: 480, height: 360))
        nav.path = []

        // Statistics with a few weeks of sample history
        let cal = Calendar.current
        for d in 0..<40 where d % 4 != 3 {
            for k in 0..<(1 + (d * 7) % 4) {
                let start = cal.date(byAdding: .day, value: -d, to: Date())!.addingTimeInterval(TimeInterval(-3600 * (k + 1)))
                c.addRecord(SessionRecord(phase: .flow, title: ["Report", "Design review", "Reading"][k % 3], tagID: c.tags[k % 3].id,
                                          startedAt: start, endedAt: start.addingTimeInterval(1500),
                                          plannedSeconds: 1500, focusedSeconds: 1500, completed: true))
            }
        }
        render(StatisticsView(c: c, onBack: {}), "14-statistics", out, size: NSSize(width: 420, height: 1000))
        render(MiniView(c: c), "15-mini", out)
        renderPills(out)
        render(GlowView(color: Color(nsColor: Theme.accentGlowNS)).background(Color(white: 0.92)), "17-glow", out, size: NSSize(width: 900, height: 560))
        check(c.settings.menuBarIconStyle == .pill && c.settings.glowScreenEdgesOnCompletion, "pill timer and glow are on by default")
        check(Streaks.compute(days: c.records.filter { $0.completed && $0.phase == .flow }.map(\.endedAt)).current >= 30, "streak counts sample history")
        check(StatsMath.csv(c.records, tags: c.tags).hasPrefix("Type,Title,Tag,Started"), "CSV export has header")

        // Automation
        Automation.handle(URL(string: "opendoro://title?text=From%20URL")!)
        Automation.handle(URL(string: "opendoro://duration?minutes=45&phase=flow")!)
        check(c.title == "From URL" && c.durations.flowMinutes == 45, "URL scheme sets title and duration")
        Automation.setTag(c, "work")
        check(c.selectedTag?.title == "Work", "tag selection by title")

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
