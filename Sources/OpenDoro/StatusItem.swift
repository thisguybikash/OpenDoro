import AppKit
import Carbon.HIToolbox
import Combine

/// Menu-bar item with Flow's five icon styles. Left click toggles the main window;
/// right click (or ⌃-click) opens a menu with timer controls.
@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private var cancellables: Set<AnyCancellable> = []
    private let c = TimerController.shared

    override init() {
        super.init()
        item.autosaveName = "OpenDoroStatusItem"
        if let b = item.button {
            b.target = self
            b.action = #selector(clicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            b.imagePosition = .imageLeading
        }
        c.objectWillChange
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in DispatchQueue.main.async { MainActor.assumeIsolated { self?.render() } } }
            .store(in: &cancellables)
        render()
    }

    /// The icon's own window in the menu bar (for the live check's pictures).
    var buttonWindow: NSWindow? { item.button?.window }

    var buttonFrameOnScreen: NSRect? {
        guard let b = item.button, let w = b.window else { return nil }
        return w.convertToScreen(b.convert(b.bounds, to: nil))
    }

    @objc private func clicked(_ sender: NSStatusBarButton) {
        let e = NSApp.currentEvent
        if e?.type == .rightMouseUp || e?.modifierFlags.contains(.control) == true {
            pop(buildMenu())
        } else {
            WindowManager.shared.toggleMainWindow()
        }
    }

    /// The "Choose tag" shortcut: the tag menu opens from the icon, ready for the arrow keys,
    /// typing a tag's name and Return, without opening the window.
    func showTagMenu() {
        guard !c.isLocked else { NSSound.beep(); return }
        pop(SessionMenu.menu(c))
    }

    private func pop(_ m: NSMenu) {
        item.menu = m
        item.button?.performClick(nil)
        item.menu = nil
    }

    private func buildMenu() -> NSMenu {
        let m = NSMenu()
        @discardableResult
        func add(_ t: String, _ key: String = "", hotkey: HotkeyAction? = nil, enabled: Bool = true,
                 _ f: @escaping @MainActor () -> Void) -> NSMenuItem {
            let i = ClosureMenuItem(title: t, keyEquivalent: key, action: f)
            i.isEnabled = enabled
            if let hotkey { showShortcut(hotkey, on: i) }
            m.addItem(i)
            return i
        }
        let running = c.state == .running
        add(running ? "Stop" : "Start", hotkey: .toggleTimer, enabled: !running || c.canStop) { [c] in c.toggle() }
        add(c.phase.isBreak ? "Skip Break" : "Skip Session", hotkey: .skip, enabled: c.canSkip) { [c] in c.skip() }
        add("Reset Cycle", hotkey: .resetCycle, enabled: c.canRestartCycle) { [c] in c.restartCycle() }
        let tag = add("Tag: \(c.selectedTag?.title ?? "None")", hotkey: .chooseTag, enabled: !c.isLocked) {}
        tag.submenu = SessionMenu.menu(c)
        m.addItem(.separator())
        add("Show Window", hotkey: .toggleWindow) { WindowManager.shared.showMainWindow() }
        add("Statistics") { WindowManager.shared.showStatistics() }
        add("Settings…", ",") { WindowManager.shared.showSettings() }
        m.addItem(.separator())
        add("Quit OpenDoro", "q") { NSApp.terminate(nil) }
        return m
    }

    /// Shows a global shortcut next to its menu item, as the menu's own shortcuts are shown.
    /// Only while global shortcuts are on, and only for letter, number and Space keys.
    private func showShortcut(_ a: HotkeyAction, on i: NSMenuItem) {
        guard c.settings.enableGlobalHotkeys else { return }
        let combo = c.settings.hotkeys[a] ?? a.defaultCombo
        let key = combo.key == "Space" ? " " : combo.key.lowercased()
        guard key.count == 1 else { return }
        var flags: NSEvent.ModifierFlags = []
        if combo.modifiers & UInt32(cmdKey) != 0 { flags.insert(.command) }
        if combo.modifiers & UInt32(optionKey) != 0 { flags.insert(.option) }
        if combo.modifiers & UInt32(controlKey) != 0 { flags.insert(.control) }
        if combo.modifiers & UInt32(shiftKey) != 0 { flags.insert(.shift) }
        i.keyEquivalent = key
        i.keyEquivalentModifierMask = flags
    }

    /// Shows the icon in the chosen style.
    private func render() {
        guard let b = item.button else { return }
        let s = c.settings
        let colored = s.menuBarColoring == .always || (s.menuBarColoring == .breaks && c.phase.isBreak)
        let started = c.state != .pending
        let look = Self.look(style: s.menuBarIconStyle, state: c.state, progress: c.progress, time: formatTime(c.remaining),
                             label: s.labelInMenuBarIcon && c.phase == .focus && started ? c.label : nil,
                             tint: colored ? Theme.nsColor(for: c.phase) : nil,
                             textTint: colored ? Theme.palette(c.phase).textNS : nil)
        b.imagePosition = look.position
        b.image = look.image
        b.attributedTitle = look.title
        let time = formatTime(c.remaining)
        b.toolTip = started ? "OpenDoro — \(c.label), \(time) left" + (c.state == .paused ? " (paused)" : "") : "OpenDoro — \(c.label)"
    }

    /// What the icon shows in each style (see MenuBarArt): the ring fills as the session runs and
    /// turns into two bars when paused; the time is in medium monospaced digits. Shapes take the
    /// fill colour (`tint`); text the text colour, which is lighter on a dark menu bar.
    static func look(style: MenuBarIconStyle, state: TimerState, progress: Double, time: String, label: String?,
                     tint: NSColor?, textTint: NSColor?) -> (image: NSImage?, title: NSAttributedString, position: NSControl.ImagePosition) {
        let running = state == .running, paused = state == .paused, started = state != .pending
        let text = started ? ([label, time].compactMap { $0 }.joined(separator: " · ")) : ""
        let mark = paused ? MenuBarArt.pause(tint: tint) : MenuBarArt.ring(progress: started ? progress : 0, tint: tint)
        let font = MenuBarArt.timeFont, labelFont = NSFont.systemFont(ofSize: 13, weight: .medium)
        func t(_ s: String, _ f: NSFont) -> NSAttributedString {
            var a: [NSAttributedString.Key: Any] = [.font: f]
            if let textTint { a[.foregroundColor] = textTint }
            return NSAttributedString(string: s, attributes: a)
        }
        switch style {
        case .pill:
            // Flow's Default: the time on a soft capsule, filled with the colour during a break.
            return (MenuBarArt.pill(time: time, active: running, tint: tint), t(label.map { $0 + " " } ?? "", labelFont), .imageTrailing)
        case .default:
            // The ring, and the time once a session has started.
            return (mark, t(text.isEmpty ? "" : " " + text, font), .imageLeading)
        case .classic:
            // Just the time; the empty ring before Start, the bars when paused.
            return (!started || paused ? mark : nil, t(started ? (paused ? " " : "") + text : "", font), .imageLeading)
        case .solid:
            // The time in a filled rounded rectangle; outlined while stopped.
            return (MenuBarArt.solid(text: started ? text : time, filled: running, tint: tint), t("", font), .imageLeading)
        case .circular:
            // Only the ring (the time is in the tooltip): the quietest style.
            return (mark, t(label.map { " " + $0 } ?? "", labelFont), .imageLeading)
        case .progressBar:
            // A small bar that fills, and the time; the bars when paused.
            return (paused ? mark : MenuBarArt.bar(progress: started ? progress : 0, tint: tint), t(text.isEmpty ? "" : " " + text, font), .imageLeading)
        }
    }

    /// The pill, for the snapshots.
    static func pillImage(time: String, filled: Bool, tint: NSColor?) -> NSImage {
        MenuBarArt.pill(time: time, active: filled, tint: tint)
    }

    private func attributed(_ s: String, _ font: NSFont, _ tint: NSColor?) -> NSAttributedString {
        var a: [NSAttributedString.Key: Any] = [.font: font]
        if let tint { a[.foregroundColor] = tint }
        return NSAttributedString(string: s, attributes: a)
    }

}

final class ClosureMenuItem: NSMenuItem {
    private let run: @MainActor () -> Void
    init(title: String, keyEquivalent: String, action: @escaping @MainActor () -> Void) {
        run = action
        super.init(title: title, action: #selector(fire), keyEquivalent: keyEquivalent)
        target = self
    }
    required init(coder: NSCoder) { fatalError() }
    @objc private func fire() { MainActor.assumeIsolated { run() } }
}

extension NSImage {
    func tinted(_ color: NSColor) -> NSImage {
        let img = NSImage(size: size, flipped: false) { r in
            self.draw(in: r)
            color.set()
            r.fill(using: .sourceAtop)
            return true
        }
        img.isTemplate = false
        return img
    }
}
