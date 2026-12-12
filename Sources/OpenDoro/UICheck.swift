import AppKit
import UserNotifications
import SwiftUI

/// `--ui-check <folder>`: runs the app for real (menu bar icon, the main window on screen) and works
/// its window the way you would: mouse clicks on its buttons, keys, a drag, the menu bar icon.
/// It prints one line per check and saves pictures of the window to the folder. Run it with
/// `--data-dir` pointing at a copy of your data: it starts and skips sessions.
@MainActor
enum UICheck {
    private static var ok = true
    private static var dir = URL(fileURLWithPath: ".")
    private static var c: TimerController { .shared }
    private static var wm: WindowManager { .shared }

    static func start(dir: String) {
        self.dir = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: self.dir, withIntermediateDirectories: true)
        Task { @MainActor in
            await run()
            print(ok ? "UI CHECK PASSED" : "UI CHECK FAILED")
            exit(ok ? 0 : 1)
        }
    }

    /// `--notify-check` (run from the app bundle): whether macOS lets OpenDoro post notifications,
    /// asking if it hasn't yet, then posts one and confirms it reached Notification Center.
    static func notifyCheck() {
        let n = SystemNotifications.shared
        print("bundle: \(Bundle.main.bundleIdentifier ?? "none"), available: \(SystemNotifications.available)")
        guard SystemNotifications.available else { print("NOTIFY CHECK: not an app bundle"); exit(1) }
        n.setUp(askIfNeeded: true)
        // Ask outright, to print macOS's own answer. (Started as a bare executable rather than
        // through Launch Services, macOS refuses with "Notifications are not allowed for this
        // application"; launch the app with `open` for this check.)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { granted, error in
            print("macOS answered: granted \(granted), error: \(error.map { "\(($0 as NSError).domain) \(($0 as NSError).code): \($0.localizedDescription)" } ?? "none")")
        }
        Task { @MainActor in
            // Wait for an answer to macOS's question, if it asked (up to two minutes).
            for _ in 0..<240 {
                await wait(0.5)
                n.refresh()
                if n.status == .allowed || n.status == .denied { break }
            }
            print("status: \(n.status)")
            guard n.status == .allowed else { print("NOTIFY CHECK: not allowed"); exit(2) }
            let posted = n.post(title: "Session completed.", body: "OpenDoro's notifications are working.")
            await wait(1.5)
            let delivered: [UNNotification] = await withCheckedContinuation { cont in
                UNUserNotificationCenter.current().getDeliveredNotifications { cont.resume(returning: $0) }
            }
            let found = delivered.contains { $0.request.content.title == "Session completed." && $0.request.content.categoryIdentifier == SystemNotifications.category }
            print("posted: \(posted), in Notification Center: \(found) (\(delivered.count) delivered)")
            print(found ? "NOTIFY CHECK PASSED" : "NOTIFY CHECK FAILED")
            exit(found ? 0 : 3)
        }
    }

    /// `--readme-shots <folder>`: the README's screenshots, from the real window, in light and dark.
    /// Run it with `--data-dir` pointing at a new, empty folder: it fills it with sample tags and
    /// history, so none of your own appear.
    static func readmeShots(dir: String) {
        self.dir = URL(fileURLWithPath: dir, isDirectory: true)
        try? FileManager.default.createDirectory(at: self.dir, withIntermediateDirectories: true)
        Task { @MainActor in
            guard c.records.isEmpty else {
                print("Use an empty --data-dir: this one has history in it."); exit(1)
            }
            c.settings.keepWindowOnTop = true
            c.settings.hideWindowOnTimerStart = false
            c.settings.glowScreenEdgesOnCompletion = false
            c.settings.enableWebBlocking = false
            c.settings.enableAppBlocking = false
            // A few weeks of sessions across the sample tags, as in the snapshots.
            let cal = Calendar.current
            for d in 0..<40 where d % 4 != 3 {
                for k in 0..<(1 + (d * 7) % 4) {
                    let start = cal.date(byAdding: .day, value: -d, to: Date())!.addingTimeInterval(TimeInterval(-3600 * (k + 1)))
                    c.addRecord(SessionRecord(phase: .focus, tagID: c.tags[k % c.tags.count].id, startedAt: start,
                                              endedAt: start.addingTimeInterval(1500), plannedSeconds: 1500, focusedSeconds: 1500, completed: true))
                }
            }
            c.selectTag(c.tags.first { $0.title == "Work" }?.id)
            wm.showMainWindowAtLaunch()
            await wait(1.5)
            for (appearance, suffix) in [(AppearanceMode.light, ""), (.dark, "-dark")] {
                c.settings.appearance = appearance
                c.restartCycle()
                c.next(); c.next()            // the second session of the cycle: one dot done
                c.start()
                c.fastForward(6 * 60 + 57)   // 18:03 left
                MainRoute.shared.go(.timer)
                await wait(1.2)
                shot("timer\(suffix)")
                MainRoute.shared.go(.statistics)
                await wait(1.0)
                shot("statistics\(suffix)")
                MainRoute.shared.go(.settings)
                await wait(1.0)
                shot("settings\(suffix)")
                c.skip()                      // a break, in its colour
                MainRoute.shared.go(.timer)
                await wait(1.2)
                shot("break\(suffix)")
            }
            c.restartCycle()
            print("README screenshots in \(self.dir.path)")
            exit(0)
        }
    }

    private static func check(_ cond: Bool, _ what: String) {
        print(cond ? "ok   \(what)" : "FAIL \(what)")
        if !cond { ok = false }
    }

    private static func wait(_ s: Double = 0.6) async { try? await Task.sleep(nanoseconds: UInt64(s * 1e9)) }

    private static var window: NSWindow? { NSApp.windows.first { $0 is MainWindow } }

    private static func run() async {
        // Start from a known state: on top, on the timer, no remembered place, timer stopped.
        UserDefaults.standard.removeObject(forKey: "MainWindowTopLeft")
        c.settings.keepWindowOnTop = true
        c.settings.hideWindowOnTimerStart = true
        c.settings.fullscreenAtStartOfBreak = false
        c.settings.allowNotifications = false
        c.settings.glowScreenEdgesOnCompletion = false
        c.settings.enableCommitmentMode = false
        c.restartCycle()
        wm.showMainWindowAtLaunch()
        await wait(1.5)

        guard let w = window else { check(false, "the main window opens"); return }
        check(w.isVisible, "the window opens")
        if !w.isKeyWindow {
            // macOS may not bring forward an app started from a shell; a real click on the icon does.
            NSApp.activate(ignoringOtherApps: true); w.makeKeyAndOrderFront(nil); await wait(0.5)
        }
        print("note key window: \(w.isKeyWindow), app active: \(NSApp.isActive)")
        check(abs(w.frame.width - WindowManager.width) < 1, "the window is \(Int(WindowManager.width)) wide (\(Int(w.frame.width)))")
        check(!w.styleMask.contains(.resizable) && !w.styleMask.contains(.miniaturizable), "no resize or minimise")
        let shown = [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton].filter { w.standardWindowButton($0)?.isHidden == false }
        check(shown.isEmpty, "no traffic-light buttons")
        check(w.level == .floating && w.collectionBehavior.contains(.canJoinAllSpaces) && w.collectionBehavior.contains(.fullScreenAuxiliary),
              "on top, on every Space and over full-screen apps")
        let timerHeight = w.frame.height
        check(timerHeight > 250 && timerHeight < 340, "the window fits the timer (\(Int(timerHeight)) tall)")
        if let icon = wm.statusItem?.buttonFrameOnScreen {
            check(abs(w.frame.midX - icon.midX) < 2 || w.frame.minX <= 9 || w.frame.maxX >= (w.screen?.visibleFrame.maxX ?? 0) - 9,
                  "it opens under the menu bar icon")
            check(w.frame.maxY <= icon.minY && icon.minY - w.frame.maxY < 40, "just below the menu bar")
        }
        shot("01-timer")
        // Every hover tint at once, to see them: the ×, the header's buttons and the tag.
        HoverPreview.on = true
        await wait(0.4)
        shot("01-timer-hover")
        HoverPreview.on = false
        await wait(0.3)
        let top = w.frame.maxY

        // The header's buttons, clicked with the mouse (they sit where a title bar would be).
        // (A first click while another app is in front needs a real click: a synthesized event
        // can't make macOS bring the app forward. The window accepts first clicks for that.)
        if let hit = w.contentView?.superview?.hitTest(NSPoint(x: 318, y: w.frame.height - 26)) {
            check(hit.acceptsFirstMouse(for: nil), "the header takes a first click while another app is in front")
        }
        let savedPlace = UserDefaults.standard.string(forKey: "MainWindowTopLeft")
        check(press("Settings"), "click Settings")
        // Film the change: the page fades and slides in while the window eases to its height.
        var frames: [CGImage] = []
        var heights: [Int] = []
        for _ in 0..<100 where MainRoute.shared.tab != .settings { try? await Task.sleep(nanoseconds: 5_000_000) }
        for _ in 0..<9 {
            try? await Task.sleep(nanoseconds: 40_000_000)
            if let img = capture() { frames.append(img) }
            heights.append(Int(w.frame.height))
        }
        print("note window height while it eases: \(heights)")
        check(heights.contains { $0 > Int(timerHeight) + 2 && $0 < Int(WindowManager.maxHeight) - 2 },
              "the window eases to the new page's height rather than jumping")
        filmstrip(frames, "motion-settings")
        await wait()
        check(MainRoute.shared.tab == .settings && SettingsNav.shared.path.isEmpty, "Settings opens on its first page")
        check(abs(w.frame.height - WindowManager.maxHeight) < 1, "Settings is taller: the window grows to its most (\(Int(w.frame.height)))")
        check(abs(w.frame.maxY - top) < 1, "the window keeps its top edge as it grows")
        check(UserDefaults.standard.string(forKey: "MainWindowTopLeft") == savedPlace,
              "the window easing to a page's height isn't taken for a drag")
        shot("02-settings")

        SettingsNav.shared.push(.appearance)
        await wait()
        check(SettingsNav.shared.path == [.appearance], "Appearance opens")
        shot("03-appearance")
        key(53)   // Esc
        await wait()
        check(MainRoute.shared.tab == .settings && SettingsNav.shared.path.isEmpty, "Esc goes back a page")
        SettingsNav.shared.push(.about)
        await wait()
        shot("04-about")
        check(abs(w.frame.maxY - top) < 1, "pages keep the window's top edge")
        key(53); await wait(0.3)
        key(53); await wait()
        check(MainRoute.shared.tab == .timer, "Esc on Settings' first page goes back to the timer")
        check(abs(w.frame.height - timerHeight) < 1, "the window shrinks back to the timer")
        check(abs(w.frame.maxY - top) < 1, "and keeps its top edge")

        check(press("Statistics"), "click Statistics")
        await wait()
        check(MainRoute.shared.tab == .statistics, "Statistics opens")
        shot("05-statistics")
        check(press("Back"), "click Back")
        await wait()
        check(MainRoute.shared.tab == .timer, "Back goes to the timer")

        key(19, chars: "2", command: true); await wait()
        check(MainRoute.shared.tab == .statistics, "⌘2 opens Statistics")
        key(18, chars: "1", command: true); await wait()
        check(MainRoute.shared.tab == .timer, "⌘1 goes back to the timer")
        key(43, chars: ",", command: true); await wait()
        check(MainRoute.shared.tab == .settings, "⌘, opens Settings")
        key(53); await wait()

        // More opens its menu; the check closes it again.
        var moreTitles: [String] = []
        let token = NotificationCenter.default.addObserver(forName: NSMenu.didBeginTrackingNotification, object: nil, queue: nil) { n in
            guard let m = n.object as? NSMenu else { return }
            moreTitles = m.items.map(\.title)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { m.cancelTracking() }
        }
        check(press("More"), "click More")
        await wait(1.0)
        NotificationCenter.default.removeObserver(token)
        check(moreTitles.filter { !$0.isEmpty } == ["How It Works", "Keyboard Shortcuts…", "About OpenDoro", "Quit OpenDoro"],
              "More lists How It Works, Keyboard Shortcuts, About and Quit (\(moreTitles.filter { !$0.isEmpty }))")

        // A break fills the timer with the break's colour.
        check(press("Skip"), "click Skip")
        await wait(0.8)
        check(c.phase.isBreak, "Skip moves on to the break")
        shot("06-break")
        if let px = pixel(x: 20, yFromTop: w.frame.height / 2) {
            let fill = Theme.nsColor(for: c.phase)
            var expected = fill
            w.effectiveAppearance.performAsCurrentDrawingAppearance { expected = fill.usingColorSpace(.sRGB) ?? fill }
            print("note window \(hex(px)), break colour \(hex(expected))")
            let d = abs(px.redComponent - expected.redComponent) + abs(px.greenComponent - expected.greenComponent) + abs(px.blueComponent - expected.blueComponent)
            check(d < 0.06, "the window is the break's colour (off by \(String(format: "%.3f", d)))")
        } else {
            print("note the window picture couldn't be read, so its colour isn't checked")
        }
        check(press("Reset Cycle"), "click Reset Cycle")
        await wait(0.8)
        check(!c.phase.isBreak && c.position.focusIndex == 0, "Reset Cycle goes back to the first session")

        // A window moved by you is remembered. (A synthesized drag can't move a window, so this
        // moves it the way AppKit does at the end of a drag; the drag itself is for a person to try.)
        check(w.isMovableByWindowBackground, "the window can be dragged by its background")
        w.setFrameOrigin(NSPoint(x: w.frame.minX - 140, y: w.frame.minY - 90))
        await wait(0.3)
        check(UserDefaults.standard.string(forKey: "MainWindowTopLeft") != nil, "a moved window's place is remembered")
        let place = NSPoint(x: w.frame.minX, y: w.frame.maxY)

        // × closes; the menu bar icon opens it again at the remembered place, and closes it.
        check(press("Close"), "click ×")
        await wait()
        check(!w.isVisible, "× closes the window")
        wm.toggleMainWindow()
        await wait()
        check(w.isVisible && abs(w.frame.minX - place.x) < 1 && abs(w.frame.maxY - place.y) < 1, "the icon opens it where it was dragged")
        check(MainRoute.shared.tab == .timer, "it opens on the timer")
        NSApp.deactivate()
        await wait()
        check(w.isVisible, "on top, it stays open when another app is in front")
        wm.toggleMainWindow()
        await wait()
        check(!w.isVisible, "the icon closes it")
        wm.toggleMainWindow(); await wait()
        key(13, chars: "w", command: true); await wait()
        check(!w.isVisible, "⌘W closes it")
        wm.toggleMainWindow(); await wait()
        key(53); await wait()
        check(!w.isVisible, "Esc on the timer closes it")

        // A place that's no longer on a screen falls back to under the icon.
        UserDefaults.standard.set(NSStringFromPoint(NSPoint(x: -9000, y: 9000)), forKey: "MainWindowTopLeft")
        wm.showMainWindow(); await wait()
        if let icon = wm.statusItem?.buttonFrameOnScreen { check(w.frame.maxY <= icon.minY && icon.minY - w.frame.maxY < 40, "an off-screen place falls back to under the icon") }

        // Keep Window on Top off: an ordinary window.
        c.settings.keepWindowOnTop = false
        await wait()
        check(w.level == .normal && w.collectionBehavior.isEmpty, "Keep Window on Top off makes it an ordinary window")
        c.settings.keepWindowOnTop = true
        await wait()
        check(w.level == .floating, "and on again")

        // Space starts the timer, which hides the window (Hide Window When Timer Starts).
        key(49, chars: " "); await wait()
        check(c.state == .running, "Space starts the timer")
        check(!w.isVisible, "starting a session hides the window")
        wm.showMainWindow(); await wait()
        shot("07-running")
        check(press("Pause"), "click Pause")
        await wait()
        check(c.state == .paused, "the round button pauses the timer")
        c.restartCycle()
        wm.hideMainWindow()

        // The menu bar icon, in each style, as drawn in the real menu bar.
        let style = c.settings.menuBarIconStyle
        c.start()
        await wait(1.2)
        for st in MenuBarIconStyle.allCases {
            c.settings.menuBarIconStyle = st
            await wait(0.5)
            check(shotMenuBar("menubar-\(st.rawValue)"), "the menu bar icon draws in the \(st.title) style")
        }
        c.settings.menuBarIconStyle = .default
        c.toggle()
        await wait(0.5)
        check(c.state == .paused, "paused")
        shotMenuBar("menubar-default-paused")
        c.settings.menuBarIconStyle = style
        c.restartCycle()
        await checkFirstClicks()
    }

    /// A break and its notice usually come up while you're working in another app, so OpenDoro
    /// isn't in front. Their buttons must then work on the first click, not just bring OpenDoro
    /// forward. (A synthesized click can't stand in for that, so this checks the views take it.)
    private static func checkFirstClicks() async {
        func takesFirstClick(_ win: NSWindow?, at p: NSPoint) -> Bool {
            guard let win, let root = win.contentView?.superview ?? win.contentView,
                  let hit = root.hitTest(p) else { return false }
            return hit.acceptsFirstMouse(for: nil)
        }
        wm.showFullscreenBreak()
        await wait(0.8)
        if let b = wm.fullscreen.first {
            check(takesFirstClick(b, at: NSPoint(x: b.frame.width / 2, y: b.frame.height / 2 - 120)),
                  "the full-screen break's buttons work on the first click while another app is in front")
        } else { check(false, "the full-screen break opens") }
        wm.closeFullscreenBreak()
        await wait(0.5)
        Toast.show(.init(title: "Website blocking needs permission", message: "Allow OpenDoro to control your browser.",
                         accent: .warning, actions: [.init(title: "Open Settings") {}]), sound: nil)
        var xs: [Int] = []
        for _ in 0..<8 { xs.append(Int(Toast.panel?.frame.minX ?? 0)); try? await Task.sleep(nanoseconds: 40_000_000) }
        print("note the notice's left edge as it comes in: \(xs)")
        check(Motion.reduceMotion || (xs.first! > xs.last! && xs.contains { $0 < xs.first! && $0 > xs.last! }),
              "the notice slides in from the screen's edge")
        await wait(0.6)
        if let t = Toast.panel {
            check(t.canBecomeKey && takesFirstClick(t, at: NSPoint(x: t.frame.width - 40, y: 26)),
                  "the notice's buttons work on the first click while another app is in front")
            saveBackdrop(t, "notice")
            Toast.pointer(inside: true)
            HoverPreview.on = true
            await wait(0.5)
            check(!Toast.leavesBySelf, "the notice stays while the pointer is over it")
            if let p = Toast.panel { saveBackdrop(p, "notice-hover") }
            HoverPreview.on = false
            Toast.pointer(inside: false)
            check(Toast.leavesBySelf, "and goes by itself once the pointer leaves")
        } else { check(false, "the notice opens") }
        Toast.dismiss()
        await wait(0.3)

        // A session that ends: a macOS notification, never OpenDoro's own notice. (This check runs
        // outside the app bundle, where macOS won't deliver one; `--notify-check` covers delivery.)
        let glow = c.settings.glowScreenEdgesOnCompletion, full = c.settings.fullscreenAtStartOfBreak
        let auto = c.settings.durations.startBreakAutomatically, notes = c.settings.allowNotifications
        c.settings.glowScreenEdgesOnCompletion = false
        c.settings.fullscreenAtStartOfBreak = false
        c.settings.durations.startBreakAutomatically = false
        c.settings.allowNotifications = true
        c.restartCycle()
        c.start()
        c.fastForward(c.plannedSeconds + 1)
        c.reconcile()
        await wait(0.8)
        check(c.records.last?.completed == true && Toast.panel == nil,
              "a finished session shows no notice of OpenDoro's own (it's a macOS notification)")
        c.settings.glowScreenEdgesOnCompletion = glow
        c.settings.fullscreenAtStartOfBreak = full
        c.settings.durations.startBreakAutomatically = auto
        c.settings.allowNotifications = notes
        c.restartCycle()
    }

    /// A window as it looks on screen, with whatever is behind it (for glass), as a picture.
    private static func saveBackdrop(_ win: NSWindow, _ name: String) {
        guard let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
              let screen = win.screen ?? NSScreen.main else { return }
        let f = unsafeBitCast(sym, to: CaptureFn.self)
        // Core Graphics measures from the top of the main screen.
        let top = NSScreen.screens.first?.frame.maxY ?? screen.frame.maxY
        let r = CGRect(x: win.frame.minX, y: top - win.frame.maxY, width: win.frame.width, height: win.frame.height)
        // 4 | 8: this window and everything below it on screen; 1: no shadow framing.
        guard let img = f(r, 12, UInt32(truncatingIfNeeded: win.windowNumber), 1)?.takeRetainedValue() else { return }
        try? NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:])?
            .write(to: dir.appendingPathComponent("\(name).png"))
    }

    /// Frames side by side, scaled down, left to right in time.
    private static func filmstrip(_ frames: [CGImage], _ name: String) {
        guard !frames.isEmpty else { return }
        let scale: CGFloat = 0.35
        let w = frames.map { CGFloat($0.width) * scale }.max()!, h = frames.map { CGFloat($0.height) * scale }.max()!
        let sheet = NSImage(size: NSSize(width: w * CGFloat(frames.count) + 4 * CGFloat(frames.count - 1), height: h), flipped: true) { _ in
            NSColor(white: 0.5, alpha: 1).setFill(); NSRect(x: 0, y: 0, width: 99999, height: h).fill()
            for (i, f) in frames.enumerated() {
                let r = NSRect(x: CGFloat(i) * (w + 4), y: 0, width: CGFloat(f.width) * scale, height: CGFloat(f.height) * scale)
                NSImage(cgImage: f, size: .zero).draw(in: r, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            return true
        }
        if let tiff = sheet.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff) {
            try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
        }
    }

    /// The menu bar icon's button, drawn as it is in the menu bar. (macOS 26 draws status items
    /// itself, so their windows can't be pictured; the button draws the same image and title.)
    @discardableResult
    private static func shotMenuBar(_ name: String) -> Bool {
        guard let b = wm.statusItem?.buttonWindow?.contentView, b.bounds.width > 4,
              let rep = b.bitmapImageRepForCachingDisplay(in: b.bounds) else { return false }
        b.cacheDisplay(in: b.bounds, to: rep)
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
        return rep.pixelsWide > 10
    }

    // MARK: Working the window

    /// Where each control is, from the window's top-left corner, in points. SwiftUI builds its
    /// accessibility tree only for assistive apps, so the check clicks by place: the timer's
    /// header and button have a fixed layout (see TimerCard and DetailPage).
    private static let places: [String: NSPoint] = [
        "Close": NSPoint(x: 26, y: 26),
        "Skip": NSPoint(x: 202, y: 26), "Reset Cycle": NSPoint(x: 238, y: 26),
        "Statistics": NSPoint(x: 282, y: 26), "Settings": NSPoint(x: 318, y: 26), "More": NSPoint(x: 354, y: 26),
        "Back": NSPoint(x: 31, y: 31),
        "Start": NSPoint(x: 190, y: 220), "Pause": NSPoint(x: 190, y: 220),
    ]

    /// Clicks a control with a real mouse click at its centre.
    @discardableResult
    private static func press(_ label: String) -> Bool {
        guard let w = window, let p = places[label] else { print("     (no place for \(label))"); return false }
        let pt = NSPoint(x: p.x, y: w.frame.height - p.y)
        afterFocus(w, "clicking \(label)") { click(pt, in: w) }
        return true
    }

    private static func mouse(_ t: NSEvent.EventType, _ p: NSPoint, _ w: NSWindow) -> NSEvent {
        NSEvent.mouseEvent(with: t, location: p, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime,
                           windowNumber: w.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: t == .leftMouseUp ? 0 : 1)!
    }

    private static func click(_ p: NSPoint, in w: NSWindow) {
        NSApp.postEvent(mouse(.leftMouseDown, p, w), atStart: false)
        NSApp.postEvent(mouse(.leftMouseUp, p, w), atStart: false)
    }

    private static func drag(from p: NSPoint, by d: NSPoint) {
        guard let w = window else { return }
        NSApp.postEvent(mouse(.leftMouseDown, p, w), atStart: false)
        for i in 1...6 {
            let q = NSPoint(x: p.x + d.x * CGFloat(i) / 6, y: p.y + d.y * CGFloat(i) / 6)
            NSApp.postEvent(mouse(.leftMouseDragged, q, w), atStart: false)
        }
        NSApp.postEvent(mouse(.leftMouseUp, NSPoint(x: p.x + d.x, y: p.y + d.y), w), atStart: false)
    }

    /// Runs `send` once the window is key. A real click or key press brings the app forward
    /// first; a synthesized one can't, so when something else has taken focus (you, working on
    /// this Mac meanwhile), bring the window back and give macOS a moment before sending.
    private static func afterFocus(_ w: NSWindow, _ what: String, _ send: @escaping () -> Void) {
        guard w.isVisible, !w.isKeyWindow else { send(); return }
        print("note brought the window forward before \(what)")
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { send() }
    }

    private static func key(_ code: UInt16, chars: String = "\u{1b}", command: Bool = false) {
        guard let w = window else { return }
        afterFocus(w, "pressing a key") { postKey(code, chars: chars, command: command, w) }
    }

    private static func postKey(_ code: UInt16, chars: String, command: Bool, _ w: NSWindow) {
        let ch = code == 53 ? "\u{1b}" : chars
        for t in [NSEvent.EventType.keyDown, .keyUp] {
            let e = NSEvent.keyEvent(with: t, location: .zero, modifierFlags: command ? .command : [], timestamp: ProcessInfo.processInfo.systemUptime,
                                     windowNumber: w.windowNumber, context: nil, characters: ch, charactersIgnoringModifiers: ch,
                                     isARepeat: false, keyCode: code)!
            NSApp.postEvent(e, atStart: false)
        }
    }

    // MARK: Pictures

    private typealias CaptureFn = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?

    /// The window as it's on screen, glass and all (an app may picture its own windows).
    private static func capture(_ other: NSWindow? = nil) -> CGImage? {
        guard let w = other ?? window, let sym = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage") else { return nil }
        let f = unsafeBitCast(sym, to: CaptureFn.self)
        // .null rect = the window's bounds; option 8 = this window only; 1 = ignore its shadow.
        return f(.null, 8, UInt32(truncatingIfNeeded: w.windowNumber), 1)?.takeRetainedValue()
    }

    private static func hex(_ c: NSColor) -> String {
        String(format: "#%02X%02X%02X", Int(c.redComponent * 255), Int(c.greenComponent * 255), Int(c.blueComponent * 255))
    }

    private static func shot(_ name: String) {
        guard let img = capture() else { print("note no picture for \(name)"); return }
        let rep = NSBitmapImageRep(cgImage: img)
        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appendingPathComponent("\(name).png"))
    }

    /// A pixel of the window's picture in sRGB, the space the theme's colours are in. Core Graphics
    /// converts it from the picture's own space (Display P3 on most Macs) as it draws it.
    private static func pixel(x: CGFloat, yFromTop: CGFloat) -> NSColor? {
        guard let w = window, let img = capture(), let srgb = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let scale = CGFloat(img.width) / w.frame.width
        var px = [UInt8](repeating: 0, count: 4)
        let drawn = px.withUnsafeMutableBytes { buf -> Bool in
            guard let ctx = CGContext(data: buf.baseAddress, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4, space: srgb,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            // Place the picture so the wanted pixel lands on the context's only one.
            let px0 = (x * scale).rounded(.down), py0 = CGFloat(img.height) - (yFromTop * scale).rounded(.down) - 1
            ctx.draw(img, in: CGRect(x: -px0, y: -py0, width: CGFloat(img.width), height: CGFloat(img.height)))
            return true
        }
        guard drawn else { return nil }
        return NSColor(srgbRed: CGFloat(px[0]) / 255, green: CGFloat(px[1]) / 255, blue: CGFloat(px[2]) / 255, alpha: 1)
    }
}
