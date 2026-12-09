import AppKit
import SwiftUI

final class KeyWindow: NSWindow {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

/// Routes the main window between the timer and inline statistics.
@MainActor
final class MainRoute: ObservableObject {
    static let shared = MainRoute()
    @Published var showingStatistics = false
}

@MainActor
final class WindowManager: NSObject, NSWindowDelegate {
    static let shared = WindowManager()
    var statusItem: StatusItemController?

    private var main: NSWindow?
    private var mini: NSWindow?
    private var stats: NSWindow?
    private var settingsWin: NSWindow?
    private var fullscreen: [NSWindow] = []
    private var keyMonitor: Any?
    private var c: TimerController { .shared }

    func setUp() {
        c.onTimerStarted = { [weak self] in
            guard let self, self.c.settings.hideWindowOnTimerStart, self.c.phase == .flow else { return }
            self.main?.orderOut(nil)
            self.mini?.orderOut(nil)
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
        let level: NSWindow.Level = c.settings.keepWindowOnTop ? .floating : .normal
        main?.level = level
        mini?.level = .floating
    }

    // MARK: Main window

    func toggleMainWindow() {
        if let w = main, w.isVisible, w.isKeyWindow || NSApp.isActive { w.orderOut(nil) } else { showMainWindow() }
    }

    func hideMainWindow() {
        main?.orderOut(nil)
        mini?.orderOut(nil)
    }

    func showMainWindow() {
        if main == nil {
            let w = makeWindow(MainView(c: c, route: .shared), size: NSSize(width: 340, height: 300), title: "OpenDoro")
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.styleMask.insert(.fullSizeContentView)
            w.isMovableByWindowBackground = true
            w.standardWindowButton(.miniaturizeButton)?.isHidden = true
            w.standardWindowButton(.zoomButton)?.isHidden = true
            main = w
            position(w)
        }
        main?.level = c.settings.keepWindowOnTop ? .floating : .normal
        NSApp.activate(ignoringOtherApps: true)
        main?.makeKeyAndOrderFront(nil)
    }

    private func position(_ w: NSWindow) {
        if let f = statusItem?.buttonFrameOnScreen {
            let x = min(f.midX - w.frame.width / 2, (NSScreen.main?.visibleFrame.maxX ?? f.maxX) - w.frame.width - 8)
            w.setFrameTopLeftPoint(NSPoint(x: x, y: f.minY - 6))
        } else { w.center() }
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

    // MARK: Statistics

    func showStatistics() {
        if !c.settings.openStatisticsAsSeparateWindow {
            MainRoute.shared.showingStatistics = true
            showMainWindow()
            return
        }
        if stats == nil {
            let w = makeWindow(StatisticsView(c: c, onBack: nil), size: NSSize(width: 520, height: 640), title: "Statistics")
            w.styleMask.insert(.resizable)
            w.minSize = NSSize(width: 420, height: 480)
            w.center()
            stats = w
        }
        NSApp.activate(ignoringOtherApps: true)
        stats?.makeKeyAndOrderFront(nil)
    }

    // MARK: Settings

    func showSettings() {
        if settingsWin == nil {
            let w = makeWindow(SettingsView(c: c), size: NSSize(width: 480, height: 620), title: "Settings")
            w.styleMask.insert(.resizable)
            w.minSize = NSSize(width: 440, height: 460)
            w.center()
            settingsWin = w
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWin?.makeKeyAndOrderFront(nil)
    }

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

    /// Flow's local shortcuts: Space starts/stops, Esc closes, ⌘, opens settings.
    private func installKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            guard let self else { return e }
            let typing = e.window?.firstResponder is NSTextView
            if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "," { self.showSettings(); return nil }
            if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "w" { e.window?.performClose(nil); return nil }
            if e.modifierFlags.contains(.command), e.charactersIgnoringModifiers == "q" { NSApp.terminate(nil); return nil }
            let timerWindow = e.window === self.main || e.window === self.mini || self.fullscreen.contains { $0 === e.window }
            guard timerWindow, !typing else { return e }
            if e.keyCode == 49 { self.c.toggle(); return nil }            // Space
            if e.keyCode == 53 {                                           // Esc
                if self.fullscreen.contains(where: { $0 === e.window }) { self.closeFullscreenBreak() } else { e.window?.orderOut(nil) }
                return nil
            }
            return e
        }
    }
}
