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
        add("Mini Window") { WindowManager.shared.showMiniWindow() }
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

    private func render() {
        guard let b = item.button else { return }
        let s = c.settings
        let isBreak = c.phase.isBreak
        let colored = s.menuBarColoring == .always || (s.menuBarColoring == .breaks && isBreak)
        // Shapes (the pill, the ring) take the fill colour; text the text colour, which is lighter
        // on a dark menu bar.
        let tint: NSColor? = colored ? Theme.nsColor(for: c.phase) : nil
        let textTint: NSColor? = colored ? Theme.palette(c.phase).textNS : nil
        let time = formatTime(c.remaining)
        let showTime = c.state != .pending
        var text = showTime ? time : ""
        if s.labelInMenuBarIcon, c.phase == .focus, showTime { text = "\(c.label) · \(time)" }
        if c.state == .paused, showTime { text = "⏸ " + text }

        let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium)
        b.imagePosition = s.menuBarIconStyle == .pill ? .imageTrailing : .imageLeading
        switch s.menuBarIconStyle {
        case .pill:
            // Flow-style: just the time in a fixed-width capsule. Filled while running,
            // outlined while stopped or waiting to start.
            b.image = Self.pillImage(time: time, filled: c.state == .running, tint: tint)
            let label = s.labelInMenuBarIcon && c.phase == .focus && showTime ? c.label + " " : ""
            b.attributedTitle = attributed(label, NSFont.systemFont(ofSize: 13, weight: .medium), textTint)
        case .default:
            b.image = symbol(running: c.state == .running, tint: tint)
            b.attributedTitle = attributed(text.isEmpty ? "" : " " + text, font, textTint)
        case .classic:
            b.image = showTime ? nil : symbol(running: c.state == .running, tint: tint)
            b.attributedTitle = attributed(text, font, textTint)
        case .solid:
            b.image = solidImage(text.isEmpty ? formatTime(c.remaining) : text, font: font, tint: tint)
            b.attributedTitle = NSAttributedString(string: "")
        case .circular:
            b.image = ringImage(progress: c.progress, tint: tint)
            b.attributedTitle = attributed(text.isEmpty ? "" : " " + text, font, textTint)
        case .progressBar:
            b.image = barImage(progress: c.progress, tint: tint)
            b.attributedTitle = attributed(text.isEmpty ? "" : " " + text, font, textTint)
        }
        b.toolTip = "OpenDoro — \(c.label)"
    }

    /// Capsule sized for the widest possible time, so the menu bar never shifts as digits change.
    static func pillImage(time: String, filled: Bool, tint: NSColor?) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let widest = time.count > 5 ? "00:00:00" : "00:00"
        let tw = ceil((widest as NSString).size(withAttributes: [.font: font]).width)
        let size = NSSize(width: tw + 16, height: 17)
        let img = NSImage(size: size, flipped: false) { r in
            let base = tint ?? .black
            let pill = NSBezierPath(roundedRect: r.insetBy(dx: 0.75, dy: 0.75), xRadius: (r.height - 1.5) / 2, yRadius: (r.height - 1.5) / 2)
            let ts = (time as NSString).size(withAttributes: [.font: font])
            let origin = NSPoint(x: (r.width - ts.width) / 2, y: (r.height - ts.height) / 2)
            if filled {
                base.setFill(); pill.fill()
                if tint == nil {
                    // Template image: punch the digits out so they show the menu bar behind.
                    NSGraphicsContext.current?.compositingOperation = .destinationOut
                    (time as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: NSColor.black])
                } else {
                    (time as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: NSColor.white])
                }
            } else {
                pill.lineWidth = 1.5
                base.setStroke(); pill.stroke()
                (time as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: base])
            }
            return true
        }
        img.isTemplate = tint == nil
        return img
    }

    private func attributed(_ s: String, _ font: NSFont, _ tint: NSColor?) -> NSAttributedString {
        var a: [NSAttributedString.Key: Any] = [.font: font]
        if let tint { a[.foregroundColor] = tint }
        return NSAttributedString(string: s, attributes: a)
    }

    /// The hourglass, a touch heavier while the timer runs.
    private func symbol(running: Bool, tint: NSColor?) -> NSImage? {
        let img = Icon.hourglass.image(size: 16, weight: running ? 1.8 : 1.4).copy() as! NSImage
        img.accessibilityDescription = "OpenDoro"
        if let tint { return img.tinted(tint) }
        img.isTemplate = true
        return img
    }

    private func solidImage(_ text: String, font: NSFont, tint: NSColor?) -> NSImage {
        let attrs: [NSAttributedString.Key: Any] = [.font: font]
        let size = (text as NSString).size(withAttributes: attrs)
        let w = ceil(size.width) + 12, h: CGFloat = 18
        let img = NSImage(size: NSSize(width: w, height: h), flipped: false) { r in
            let path = NSBezierPath(roundedRect: r, xRadius: 5, yRadius: 5)
            (tint ?? .black).setFill()
            path.fill()
            if tint == nil {
                // Template: punch the text out so it adapts to light/dark menu bars.
                NSGraphicsContext.current?.compositingOperation = .destinationOut
            }
            (text as NSString).draw(at: NSPoint(x: 6, y: (h - size.height) / 2), withAttributes: [.font: font, .foregroundColor: tint == nil ? NSColor.black : NSColor.white])
            return true
        }
        img.isTemplate = tint == nil
        return img
    }

    private func ringImage(progress: Double, tint: NSColor?) -> NSImage {
        let img = NSImage(size: NSSize(width: 16, height: 16), flipped: false) { r in
            let c = NSPoint(x: r.midX, y: r.midY), radius: CGFloat = 6.5
            let base = NSBezierPath(); base.appendArc(withCenter: c, radius: radius, startAngle: 0, endAngle: 360)
            base.lineWidth = 2; (tint ?? .black).withAlphaComponent(0.3).setStroke(); base.stroke()
            let arc = NSBezierPath()
            arc.appendArc(withCenter: c, radius: radius, startAngle: 90, endAngle: 90 - 360 * CGFloat(progress), clockwise: true)
            arc.lineWidth = 2; arc.lineCapStyle = .round; (tint ?? .black).setStroke(); arc.stroke()
            return true
        }
        img.isTemplate = tint == nil
        return img
    }

    private func barImage(progress: Double, tint: NSColor?) -> NSImage {
        let img = NSImage(size: NSSize(width: 22, height: 16), flipped: false) { r in
            let track = NSRect(x: 1, y: r.midY - 2.5, width: r.width - 2, height: 5)
            (tint ?? .black).withAlphaComponent(0.3).setFill()
            NSBezierPath(roundedRect: track, xRadius: 2.5, yRadius: 2.5).fill()
            var fill = track; fill.size.width = max(5, track.width * CGFloat(progress))
            (tint ?? .black).setFill()
            NSBezierPath(roundedRect: fill, xRadius: 2.5, yRadius: 2.5).fill()
            return true
        }
        img.isTemplate = tint == nil
        return img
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
