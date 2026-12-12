import AppKit
import SwiftUI

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Routes the main window between its tabs.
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
    @Published var tab: Tab = .timer
    /// Counts the times T was pressed on the Timer tab, so the chip can open its tag menu.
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
    private var mini: NSWindow?
    private let toolbar = MainToolbar()
    private var fullscreen: [NSWindow] = []
    private var keyMonitor: Any?
    private var focusChipWhenKey = false
    private var c: TimerController { .shared }

    func setUp() {
        c.onTimerStarted = { [weak self] in
            guard let self, self.c.settings.hideWindowOnTimerStart, self.c.phase == .focus else { return }
            self.main?.orderOut(nil)
            self.mini?.orderOut(nil)
        }
        c.onBreakStarted = { [weak self] in
            guard let self, self.c.settings.fullscreenAtStartOfBreak else { return }
            self.showFullscreenBreak()
        }
        c.onBreakEnded = { [weak self] in self?.closeFullscreenBreak() }
        c.onAppearanceChanged = { [weak self] in self?.applyAppearance() }
        // The toolbar's tabs are AppKit controls; give them the new session colour.
        c.onColorsChanged = { [weak self] in self?.main?.toolbar?.validateVisibleItems() }
        applyAppearance()
        installKeyMonitor()
    }

    func applyAppearance() {
        switch c.settings.appearance {
        case .system: NSApp.appearance = nil
        case .light: NSApp.appearance = NSAppearance(named: .aqua)
        case .dark: NSApp.appearance = NSAppearance(named: .darkAqua)
        }
        let level: NSWindow.Level = c.settings.keepWindowOnTop ? .floating : .normal
        main?.level = level
        mini?.level = .floating
    }

    // MARK: Main window

    /// The menu bar icon and the "Show or hide window" hotkey: opens the window on the Timer tab, or hides it.
    func toggleMainWindow() {
        if let w = main, w.isVisible, w.isKeyWindow || NSApp.isActive { w.orderOut(nil) } else { showMainWindow() }
    }

    func hideMainWindow() {
        main?.orderOut(nil)
        mini?.orderOut(nil)
    }

    /// One window for the timer, statistics and settings, with its tabs in the toolbar.
    /// Every way of opening it names the tab; the timer is the default.
    func showMainWindow(_ tab: MainRoute.Tab = .timer) {
        if main == nil {
            let w = KeyWindow(contentRect: NSRect(origin: .zero, size: Self.savedMainSize), styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
            w.title = "OpenDoro"
            w.titleVisibility = .hidden
            w.toolbarStyle = .unified
            w.toolbar = toolbar.make()
            // Liquid Glass: the toolbar's glass controls float over the window with no line under
            // them. Pages that scroll soften their edges under their own bars instead.
            if #available(macOS 26, *) { w.titlebarSeparatorStyle = .none }
            w.isReleasedWhenClosed = false
            let host = NSHostingView(rootView: MainView(c: c, route: .shared))
            // The size is yours. Only the view's minimum (MainView, 440 × 560) limits it: a view
            // that lays out with constraints sets the window's minimum, not contentMinSize.
            host.sizingOptions = [.minSize]
            w.contentView = host
            // Set once the toolbar is in place, so the size is the content's, below the toolbar.
            w.setContentSize(Self.savedMainSize)
            // Full screen doesn't suit a window that opens from the menu bar.
            w.standardWindowButton(.zoomButton)?.isHidden = true
            w.delegate = self
            main = w
            position(w)
        }
        MainRoute.shared.tab = tab
        main?.level = c.settings.keepWindowOnTop ? .floating : .normal
        if main?.isVisible != true { focusChipWhenKey = true }
        NSApp.activate(ignoringOtherApps: true)
        main?.makeKeyAndOrderFront(nil)
    }

    /// With keyboard navigation on, AppKit gives a newly opened window's focus to its top-left
    /// control (the tabs). Once the window is key, hand focus to the session chip instead.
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

    /// Just under the menu bar icon, or in the middle of the screen when the icon has no
    /// place in a menu bar (not placed yet, or hidden in System Settings).
    private func position(_ w: NSWindow) {
        guard let icon = menuBarIcon else { w.center(); return }
        let vf = icon.screen.visibleFrame
        // Measured from the menu bar, not the icon, which slides into place.
        let top = vf.maxY < icon.screen.frame.maxY ? vf.maxY : min(icon.frame.minY, vf.maxY - NSStatusBar.system.thickness)
        let x = min(max(icon.frame.midX - w.frame.width / 2, vf.minX + 8), vf.maxX - w.frame.width - 8)
        w.setFrameTopLeftPoint(NSPoint(x: x, y: top - 6))
    }

    /// The menu bar icon and its screen, once the icon is in a menu bar.
    /// A new icon starts out below the bottom of the screen.
    private var menuBarIcon: (frame: NSRect, screen: NSScreen)? {
        guard let f = statusItem?.buttonFrameOnScreen,
              let s = NSScreen.screens.first(where: { f.midX >= $0.frame.minX && f.midX < $0.frame.maxX && abs(f.midY - $0.frame.maxY) < 60 })
        else { return nil }
        return (f, s)
    }

    /// If the window grows past an edge of its screen, move it back on. If it can't fit, the top stays visible.
    func windowDidResize(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === main, let vf = (w.screen ?? NSScreen.main)?.visibleFrame else { return }
        var o = w.frame.origin
        o.x = max(min(o.x, vf.maxX - w.frame.width), vf.minX)
        o.y = min(max(o.y, vf.minY), vf.maxY - w.frame.height)
        if o != w.frame.origin { w.setFrameOrigin(o) }
    }

    // The window's size is the same for every tab. It starts at 460 × 600 and keeps a size you set.
    static let mainMinSize = NSSize(width: 440, height: 560)
    private static let mainSizeKey = "MainWindowContentSize"

    private static var savedMainSize: NSSize {
        let s = NSSizeFromString(UserDefaults.standard.string(forKey: mainSizeKey) ?? "")
        return s.width >= mainMinSize.width && s.height >= mainMinSize.height ? s : NSSize(width: 460, height: 600)
    }

    func windowDidEndLiveResize(_ notification: Notification) {
        guard let w = notification.object as? NSWindow, w === main else { return }
        guard let size = w.contentView?.frame.size else { return }
        UserDefaults.standard.set(NSStringFromSize(size), forKey: Self.mainSizeKey)
    }

    // MARK: Mini window

    func showMiniWindow() {
        if mini == nil {
            let w = makeWindow(MiniView(c: c), size: NSSize(width: 200, height: 64), title: "OpenDoro Mini")
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.styleMask.insert(.fullSizeContentView)
            w.isMovableByWindowBackground = true
            w.standardWindowButton(.miniaturizeButton)?.isHidden = true
            w.standardWindowButton(.zoomButton)?.isHidden = true
            w.level = .floating
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            mini = w
            if let s = NSScreen.main?.visibleFrame { w.setFrameOrigin(NSPoint(x: s.maxX - 220, y: s.maxY - 100)) }
        }
        main?.orderOut(nil)
        NSApp.activate(ignoringOtherApps: true)
        mini?.makeKeyAndOrderFront(nil)
    }

    /// The Statistics tab, at the page it was on.
    func showStatistics() { showMainWindow(.statistics) }

    /// The Settings tab, at the page it was on. Callers that need a page open it after this.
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
            w.contentView = NSHostingView(rootView: FullscreenBreakView(c: c))
            w.alphaValue = 0
            w.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { $0.duration = 0.4; w.animator().alphaValue = 1 }
            fullscreen.append(w)
        }
        NSApp.activate(ignoringOtherApps: true)
        fullscreen.first?.makeKey()
    }

    func closeFullscreenBreak() {
        let ws = fullscreen
        fullscreen.removeAll()
        for w in ws {
            NSAnimationContext.runAnimationGroup({ $0.duration = 0.3; w.animator().alphaValue = 0 }, completionHandler: { w.orderOut(nil) })
        }
    }

    // MARK: Helpers

    private func makeWindow<V: View>(_ view: V, size: NSSize, title: String) -> NSWindow {
        let w = KeyWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable],
                          backing: .buffered, defer: false)
        w.title = title
        w.isReleasedWhenClosed = false
        w.contentView = NSHostingView(rootView: view)
        w.delegate = self
        return w
    }

    /// Closing a window keeps a number still being typed (a setting).
    func windowWillClose(_ notification: Notification) {
        (notification.object as? NSWindow)?.makeFirstResponder(nil)
    }

    /// Local shortcuts: ⌘1–3 switch tabs, ⌘R resets the cycle, ⌘, opens Settings. On the Timer tab,
    /// Space starts and stops, T opens the tag menu, ← and → step through the cycle. Esc goes back
    /// or closes. Keys typed into a text field reach it.
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            let typing = e.window?.firstResponder is NSTextView
            let command = e.modifierFlags.contains(.command), key = e.charactersIgnoringModifiers
            if command, key == "," { self.showSettings(); return nil }
            if command, key == "r", e.window === self.main || e.window === self.mini {
                // Like the ↺ button: not while Commitment Mode holds the session in progress.
                if self.c.canRestartCycle { self.c.restartCycle() } else { NSSound.beep() }
                return nil
            }
            if command, key == "w" { e.window?.performClose(nil); return nil }
            if command, key == "q" { NSApp.terminate(nil); return nil }
            if command, e.window === self.main, let n = key.flatMap({ Int($0) }), let tab = MainRoute.Tab(rawValue: n - 1) {
                MainRoute.shared.tab = tab   // ⌘1–3, as in Clock
                return nil
            }
            guard !typing else { return e }
            if e.window === self.main {
                if e.keyCode == 53 { self.mainWindowEscape(); return nil }
                // The Timer tab's keys; on the other tabs they work the focused control.
                guard MainRoute.shared.tab == .timer, !command, !e.modifierFlags.contains(.control),
                      !e.modifierFlags.contains(.option) else { return e }
                switch (e.keyCode, key?.lowercased()) {
                case (49, _): self.c.toggle()                                                              // Space
                case (_, "t"): if self.c.isLocked { NSSound.beep() } else { MainRoute.shared.requestTagMenu() }
                case (123, _): if self.c.canNavigate { self.c.previous() } else { NSSound.beep() }       // ←
                case (124, _): if self.c.canNavigate { self.c.next() } else { NSSound.beep() }           // →
                default: return e
                }
                return nil
            }
            guard e.window === self.mini || self.fullscreen.contains(where: { $0 === e.window }) else { return e }
            if e.keyCode == 49 { self.c.toggle(); return nil }            // Space
            if e.keyCode == 53 {                                           // Esc
                if self.fullscreen.contains(where: { $0 === e.window }) { self.closeFullscreenBreak() } else { e.window?.orderOut(nil) }
                return nil
            }
            return e
        }
    }

    /// Esc in the main window goes back one page in Settings or Statistics, or else hides the window.
    private func mainWindowEscape() {
        switch MainRoute.shared.tab {
        case .settings where !SettingsNav.shared.path.isEmpty: SettingsNav.shared.back()
        case .statistics where StatsState.shared.page != .overview: StatsState.shared.back()
        default: main?.orderOut(nil)
        }
    }
}
