import AppKit
import SwiftUI

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// The main window, which has no title bar: it closes (hides) rather than closing for good.
final class MainWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
    override func performClose(_ sender: Any?) { WindowManager.shared.hideMainWindow() }
}

/// The window floats over other apps, so a click on it should do what it says even while another
/// app is in front, rather than only bringing OpenDoro forward.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Routes the main window between its pages: the timer, and Statistics and Settings from its buttons.
@MainActor
final class MainRoute: ObservableObject {
    enum Tab: Int, CaseIterable {
        case timer, statistics, settings
        var title: String {
            switch self {
            case .timer: return "Timer"
            case .statistics: return "Statistics"
            case .settings: return "Settings"
            }
        }
    }
    static let shared = MainRoute()
    @Published var tab: Tab = .timer { didSet { forward = tab.rawValue >= oldValue.rawValue } }
    /// Whether the last change went forward (timer → Statistics → Settings) or back, for the
    /// direction a page slides in from.
    private(set) var forward = true
    /// Goes to a page from its start: Statistics' overview, Settings' first page.
    func go(_ t: Tab) {
        switch t {
        case .timer: break
        case .statistics: StatsState.shared.page = .overview
        case .settings: SettingsNav.shared.path = []
        }
        tab = t
    }
    /// Counts the times T was pressed on the timer, so the chip can open its tag menu.
    @Published private(set) var tagMenuRequests = 0
    func requestTagMenu() { tagMenuRequests += 1 }
    /// Counts the times the main window has opened, so the timer can put keyboard focus on its chip.
    @Published private(set) var opened = 0
    func windowOpened() { opened += 1 }
}

@MainActor
final class WindowManager: NSObject, NSWindowDelegate {
    static let shared = WindowManager()
    var statusItem: StatusItemController?

    private var main: NSWindow?
    private(set) var fullscreen: [NSWindow] = []
    private var keyMonitor: Any?
    private var focusChipWhenKey = false
    /// Set while the app moves the window itself, so only a drag is remembered as your place for it.
    private var movingWindow = false
    /// Height changes still animating, which move the window's origin (not a drag).
    private var resizing = 0
    /// The height the page in the window asks for (see PageHeightKey).
    private var pageHeight: CGFloat = 420
    private var c: TimerController { .shared }

    /// Every page is this wide; the height follows the page, up to `maxHeight`, then it scrolls.
    static let width: CGFloat = 380
    static let maxHeight: CGFloat = 600

    func setUp() {
        c.onTimerStarted = { [weak self] in
            guard let self, self.c.settings.hideWindowOnTimerStart, self.c.phase == .focus else { return }
            self.hideMainWindow()
        }
        c.onBreakStarted = { [weak self] in
            guard let self, self.c.settings.fullscreenAtStartOfBreak else { return }
            self.showFullscreenBreak()
        }
        c.onBreakEnded = { [weak self] in self?.closeFullscreenBreak() }
        c.onAppearanceChanged = { [weak self] in self?.applyAppearance() }
        applyAppearance()
        installKeyMonitor()
    }

    func applyAppearance() {
        switch c.settings.appearance {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        applyWindowLevel()
    }

    /// Keep Window on Top: the window floats over other apps, on every Space and over full-screen
    /// apps, until you close it (Esc, ×, or the menu bar icon). Off, it's an ordinary window.
    private func applyWindowLevel() {
        guard let w = main else { return }
        let top = c.settings.keepWindowOnTop
        w.level = top ? .floating : .normal
        w.collectionBehavior = top ? [.canJoinAllSpaces, .fullScreenAuxiliary] : []
    }

    // MARK: Main window

    /// The menu bar icon and the "Show or hide window" shortcut: opens the window on the timer, or closes it.
    /// With Keep Window on Top off, a window hidden behind another app's comes to the front instead.
    func toggleMainWindow() {
        if let w = main, w.isVisible, c.settings.keepWindowOnTop || NSApp.isActive { hideMainWindow() } else { showMainWindow() }
    }

    func hideMainWindow() {
        guard let w = main else { return }
        w.makeFirstResponder(nil)   // keeps a number still being typed (a setting)
        w.orderOut(nil)
    }

    /// One small window for the timer, statistics and settings, with no title bar: a glass × at the
    /// top left and the timer's buttons at the top right. It opens on the timer unless told otherwise.
    func showMainWindow(_ tab: MainRoute.Tab = .timer) {
        let w = main ?? makeMainWindow()
        // Opening the window shows its page at once; only moving between pages animates.
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) { MainRoute.shared.go(tab) }
        applyWindowLevel()
        if !w.isVisible {
            focusChipWhenKey = true
            w.contentView?.layoutSubtreeIfNeeded()   // so the window has the page's height before it's placed
            place(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    private func makeMainWindow() -> NSWindow {
        let w = MainWindow(contentRect: NSRect(x: 0, y: 0, width: Self.width, height: pageHeight),
                           styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = "OpenDoro"
        w.titleVisibility = .hidden
        w.titlebarAppearsTransparent = true
        if #available(macOS 26, *) { w.titlebarSeparatorStyle = .none }
        // Only a close button, and it's the glass × in the page.
        for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { w.standardWindowButton(b)?.isHidden = true }
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        let host = FirstClickHostingView(rootView: MainView(c: c, route: .shared))
        // The window's size is set here, from the height the page asks for, not by the view.
        host.sizingOptions = []
        w.contentView = host
        w.delegate = self
        main = w
        applyWindowLevel()
        return w
    }

    /// The page asks for its height; the window grows or shrinks to it, keeping its top edge where it is.
    func fitHeight(_ height: CGFloat) {
        pageHeight = height
        guard let w = main else { return }
        let h = targetHeight(w)
        guard abs(w.frame.height - h) > 0.5 else { return }
        var f = w.frame
        f.origin.y = f.maxY - h
        f.size.height = h
        // Moving between pages, the window eases to the new page's height, keeping its top edge,
        // in step with the page's own fade. Hidden, or with Reduce Motion on, it's set at once.
        guard w.isVisible, !Motion.reduceMotion else {
            movingWindow = true
            w.setFrame(f, display: true, animate: false)
            movingWindow = false
            return
        }
        resizing += 1
        Motion.animate(0.26, { w.animator().setFrame(f, display: true) },
                       completion: { [weak self] in self?.resizing -= 1 })
    }

    private func targetHeight(_ w: NSWindow) -> CGFloat {
        let room = (w.screen ?? NSScreen.main).map { w.frame.maxY - $0.visibleFrame.minY - 8 } ?? Self.maxHeight
        return max(200, min(ceil(pageHeight), Self.maxHeight, room))
    }

    /// With keyboard navigation on, AppKit gives a newly opened window's focus to its top-left
    /// control (the ×). Once the window is key, hand focus to the session chip instead.
    func windowDidBecomeKey(_ notification: Notification) {
        guard notification.object as? NSWindow === main, focusChipWhenKey else { return }
        focusChipWhenKey = false
        MainRoute.shared.windowOpened()
    }

    /// At launch macOS gives the new menu bar icon its place about a tenth of a second
    /// after it's made. Wait for that (up to a second), so the window opens under the icon.
    func showMainWindowAtLaunch(tries: Int = 20) {
        guard main == nil, menuBarIcon == nil, tries > 0 else { showMainWindow(); return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.showMainWindowAtLaunch(tries: tries - 1) }
    }

    // MARK: Where the window opens

    private static let placeKey = "MainWindowTopLeft"

    /// Where you last dragged the window, while that's still on a screen; otherwise just under the
    /// menu bar icon, like a menu, or in the middle of the screen when the icon has no place.
    private func place(_ w: NSWindow) {
        movingWindow = true
        defer { movingWindow = false }
        if let p = savedTopLeft, fits(p, w) {
            w.setFrameTopLeftPoint(p)
        } else if let icon = menuBarIcon {
            let vf = icon.screen.visibleFrame
            // Measured from the menu bar, not the icon, which slides into place.
            let top = vf.maxY < icon.screen.frame.maxY ? vf.maxY : min(icon.frame.minY, vf.maxY - NSStatusBar.system.thickness)
            let x = min(max(icon.frame.midX - w.frame.width / 2, vf.minX + 8), vf.maxX - w.frame.width - 8)
            w.setFrameTopLeftPoint(NSPoint(x: x, y: top - 6))
        } else {
            w.center()
        }
        // The room below the top may differ on this screen.
        let h = targetHeight(w)
        if abs(w.frame.height - h) > 0.5 {
            w.setFrame(NSRect(x: w.frame.minX, y: w.frame.maxY - h, width: w.frame.width, height: h), display: false)
        }
    }

    private var savedTopLeft: NSPoint? {
        guard let s = UserDefaults.standard.string(forKey: Self.placeKey) else { return nil }
        return NSPointFromString(s)
    }

    /// The window's top edge, left to right, is on a screen, below its menu bar.
    private func fits(_ p: NSPoint, _ w: NSWindow) -> Bool {
        let left = NSPoint(x: p.x + 30, y: p.y - 10), right = NSPoint(x: p.x + w.frame.width - 30, y: p.y - 10)
        return NSScreen.screens.contains { $0.visibleFrame.contains(left) && $0.visibleFrame.contains(right) }
    }

    /// A drag remembers the window's place; it opens there from now on.
    func windowDidMove(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === main, !movingWindow, resizing == 0, w.isVisible else { return }
        UserDefaults.standard.set(NSStringFromPoint(NSPoint(x: w.frame.minX, y: w.frame.maxY)), forKey: Self.placeKey)
    }

    /// The menu bar icon and its screen, once the icon is in a menu bar.
    /// A new icon starts out below the bottom of the screen.
    private var menuBarIcon: (frame: NSRect, screen: NSScreen)? {
        guard let f = statusItem?.buttonFrameOnScreen,
              let s = NSScreen.screens.first(where: { f.midX >= $0.frame.minX && f.midX < $0.frame.maxX && abs(f.midY - $0.frame.maxY) < 60 })
        else { return nil }
        return (f, s)
    }

    /// Statistics, from its overview.
    func showStatistics() { showMainWindow(.statistics) }

    /// Settings, from its first page. Callers that need another page open it after this.
    func showSettings() { showMainWindow(.settings) }

    // MARK: Fullscreen break

    func showFullscreenBreak() {
        closeFullscreenBreak()
        for screen in NSScreen.screens {
            let w = KeyWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: true)
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
            w.isReleasedWhenClosed = false
            // A break often starts while you're in another app, and macOS may not bring OpenDoro
            // forward for it: the buttons must still work on the first click.
            w.contentView = FirstClickHostingView(rootView: FullscreenBreakView(c: c))
            w.alphaValue = 0
            w.orderFrontRegardless()
            // A calm fade in: a break is a moment to slow down.
            Motion.animate(0.5, { w.animator().alphaValue = 1 })
            fullscreen.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        fullscreen.first?.makeKey()
    }

    func closeFullscreenBreak() {
        let ws = fullscreen
        fullscreen.removeAll()
        for w in ws {
            Motion.animate(0.3, { w.animator().alphaValue = 0 }, completion: { w.orderOut(nil) })
        }
    }

    /// Closing a window keeps a number still being typed (a setting).
    func windowWillClose(_ notification: Notification) {
        (notification.object as? NSWindow)?.makeFirstResponder(nil)
    }

    /// Local shortcuts: ⌘1 the timer, ⌘2 Statistics, ⌘, Settings, ⌘R resets the cycle, ⌘W closes.
    /// On the timer, Space starts and stops, T opens the tag menu, ← and → step through the cycle.
    /// Esc goes back a page, or closes the window. Keys typed into a text field reach it.
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            let typing = e.window?.firstResponder is NSTextView
            let command = e.modifierFlags.contains(.command), key = e.charactersIgnoringModifiers
            let inMain = e.window === self.main
            if command, key == "," { self.showSettings(); return nil }
            if command, key == "r", inMain {
                // Like the ↺ button: not while Commitment Mode holds the session in progress.
                if self.c.canRestartCycle { self.c.restartCycle() } else { NSSound.beep() }
                return nil
            }
            if command, key == "w" {
                if inMain { self.hideMainWindow() } else { e.window?.performClose(nil) }
                return nil
            }
            if command, key == "q" { NSApp.terminate(nil); return nil }
            if command, inMain, key == "1" { MainRoute.shared.go(.timer); return nil }
            if command, inMain, key == "2" { MainRoute.shared.go(.statistics); return nil }
            guard !typing else { return e }
            if inMain {
                if e.keyCode == 53 { self.mainWindowEscape(); return nil }
                // The timer's keys; on the other pages they work the focused control.
                guard MainRoute.shared.tab == .timer, !command, !e.modifierFlags.contains(.control),
                      !e.modifierFlags.contains(.option) else { return e }
                switch (e.keyCode, key?.lowercased()) {
                case (49, _): self.c.toggle()                                                              // Space
                case (_, "t"): if self.c.isLocked || self.c.phase.isBreak { NSSound.beep() } else { MainRoute.shared.requestTagMenu() }
                case (123, _): if self.c.canNavigate { self.c.previous() } else { NSSound.beep() }       // ←
                case (124, _): if self.c.canNavigate { self.c.next() } else { NSSound.beep() }           // →
                default: return e
                }
                return nil
            }
            guard self.fullscreen.contains(where: { $0 === e.window }) else { return e }
            if e.keyCode == 49 { self.c.toggle(); return nil }            // Space
            if e.keyCode == 53 { self.closeFullscreenBreak(); return nil } // Esc
            return e
        }
    }

    /// Esc goes back one page in Settings or Statistics, back to the timer from their first page,
    /// or closes the window on the timer.
    private func mainWindowEscape() {
        switch MainRoute.shared.tab {
        case .settings where !SettingsNav.shared.path.isEmpty: SettingsNav.shared.back()
        case .statistics where StatsState.shared.page != .overview: StatsState.shared.back()
        case .settings, .statistics: MainRoute.shared.go(.timer)
        case .timer: hideMainWindow()
        }
    }
}
