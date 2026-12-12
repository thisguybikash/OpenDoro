import AppKit
import SwiftUI

/// The height a page in the main window needs: the window fits it, up to its tallest, then the
/// page scrolls. Each page reports its own (DetailPage, TimerCard).
struct PageHeightKey: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

extension View {
    /// Reports this view's height as the page's, plus `extra` for what sits outside it (a bar).
    func reportsPageHeight(extra: CGFloat = 0) -> some View {
        background(GeometryReader { g in Color.clear.preference(key: PageHeightKey.self, value: g.size.height + extra) })
    }
}

/// The main window's content: the timer, Statistics or Settings. The window has no title bar,
/// so the pages run to its top edge. During a break the timer fills with the break's colour.
struct MainView: View {
    @ObservedObject var c: TimerController
    @ObservedObject var route: MainRoute

    private var breakFill: Bool { route.tab == .timer && c.phase.isBreak }

    var body: some View {
        Group {
            switch route.tab {
            case .timer: TimerCard(c: c, route: route)
            case .statistics: StatisticsView(c: c)
            case .settings: SettingsView(c: c)
            }
        }
        .frame(width: WindowManager.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(breakFill ? Color(nsColor: Theme.nsColor(for: c.phase)) : Color(nsColor: .windowBackgroundColor))
        .animation(.easeInOut(duration: 0.35), value: breakFill)
        .ignoresSafeArea()
        .onPreferenceChange(PageHeightKey.self) { h in
            MainActor.assumeIsolated { WindowManager.shared.fitHeight(h) }
        }
        .tint(Theme.accent)
    }
}

/// The timer, after Flow: the × and the timer's buttons along the top; the session's tag (or the
/// break), the time in big bold digits, the cycle dots, and one round Start or Stop button.
/// During a break the page is the break's colour, with white text and light glass.
struct TimerCard: View {
    @ObservedObject var c: TimerController
    @ObservedObject var route: MainRoute
    /// With keyboard navigation on, focus starts on the chip when the window opens (see WindowManager).
    @FocusState private var chipFocused: Bool
    @StateObject private var moreAnchor = MenuAnchor()
    private var onBreak: Bool { c.phase.isBreak }
    private var tint: Color { Theme.color(for: c.phase) }

    var body: some View {
        VStack(spacing: 0) {
            header
            title.padding(.top, 10)
            timeLabel.padding(.top, 2)
            endLine
            CycleDots(c: c, onColour: onBreak).padding(.top, 14)
            startStop.padding(.top, 22)
            if !c.settings.enableGlobalHotkeys && !onBreak {
                ShortcutHint(c: c).padding(.top, 14)
            }
        }
        .padding(.bottom, 26)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .reportsPageHeight()
        .foregroundStyle(onBreak ? Color.white : Color.primary)
        // On the break's colour the glass and the secondary text are the light kind.
        .environment(\.colorScheme, onBreak ? .dark : colorScheme)
        .onChange(of: route.opened) { chipFocused = true }
    }

    @Environment(\.colorScheme) private var colorScheme

    // MARK: Top bar

    /// × at the left closes the window. At the right: Skip and Reset Cycle, then Statistics,
    /// Settings and More, each group in a glass capsule.
    private var header: some View {
        HStack(spacing: 8) {
            Button { WindowManager.shared.hideMainWindow() } label: {
                IconView(.close, size: 14, weight: 1.8).frame(width: 30, height: 30).contentShape(Circle())
            }
            .buttonStyle(.plain)
            .glassCircle(fallbackFill: Color.primary.opacity(0.07))
            .help("Close (Esc)")
            .accessibilityLabel("Close")
            Spacer()
            HStack(spacing: 0) {
                HeaderButton(icon: .chevronRight, label: "Skip", help: c.canSkip ? (onBreak ? "Skip break" : "Skip session") : "Commitment Mode is on") { c.skip() }
                    .disabled(!c.canSkip)
                HeaderButton(icon: .reset, label: "Reset Cycle", help: "Reset Cycle (⌘R): back to the first session") { c.restartCycle() }
                    .disabled(!c.canRestartCycle)
            }
            .headerCapsule()
            HStack(spacing: 0) {
                HeaderButton(icon: .chart, label: "Statistics", help: "Statistics (⌘2)") { route.go(.statistics) }
                HeaderButton(icon: .settings, label: "Settings", help: "Settings (⌘,)") { route.go(.settings) }
                HeaderButton(icon: .more, label: "More", help: "More") { moreAnchor.popUp(moreMenu) }
                    .background(MenuAnchorView(anchor: moreAnchor))
            }
            .headerCapsule()
        }
        .padding(.horizontal, 12)
        .padding(.top, 12)
    }

    private var moreMenu: NSMenu {
        let m = NSMenu()
        m.addItem(ClosureMenuItem(title: "How It Works", keyEquivalent: "") { route.go(.settings); SettingsNav.shared.open(.howItWorks) })
        m.addItem(ClosureMenuItem(title: "Keyboard Shortcuts…", keyEquivalent: "") { route.go(.settings); SettingsNav.shared.open(.shortcuts) })
        m.addItem(ClosureMenuItem(title: "About OpenDoro", keyEquivalent: "") { route.go(.settings); SettingsNav.shared.open(.about) })
        m.addItem(.separator())
        m.addItem(ClosureMenuItem(title: "Quit OpenDoro", keyEquivalent: "q") { NSApp.terminate(nil) })
        return m
    }

    // MARK: Timer

    /// The session's tag, as a chip that opens the tag menu, or the break's name.
    @ViewBuilder private var title: some View {
        if onBreak {
            Text(c.phase.title)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(height: 30)
        } else {
            SessionMenu(c: c, route: route).focused($chipFocused).frame(height: 30)
        }
    }

    /// Clicking the time opens the duration menu. While Commitment Mode holds the session the time
    /// is plain text: a switched-off menu would turn it grey, which reads as stopped.
    @ViewBuilder private var timeLabel: some View {
        if c.isLocked {
            timeText
        } else {
            Menu {
                Section("\(c.phase.title) Duration") {
                    ForEach(DurationConfig.presetMinutes[c.phase] ?? [], id: \.self) { m in
                        Button("\(m) min") { c.setDuration(minutes: m, for: c.phase) }
                    }
                }
                Button("Custom…") { route.go(.settings); SettingsNav.shared.open(.customDurations) }
            } label: { timeText }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Change duration")
        }
    }

    /// Big, bold digits that keep their width as they count. Smaller with hours ("1:30:00").
    private var timeText: some View {
        Text(formatTime(c.remaining))
            .font(.system(size: c.remaining >= 3600 ? 64 : 88, weight: .semibold))
            .monospacedDigit()
            .tracking(-1)
            .foregroundStyle(onBreak ? Color.white : Color.primary)
            .opacity(c.state == .paused ? 0.55 : 1)
            .frame(height: 100)
    }

    /// When a running timer ends, or that it's stopped. Empty before Start, keeping its place.
    private var endLine: some View {
        Group {
            if c.state == .paused {
                Text("Paused")
            } else if let end = c.willCompleteAt {
                Text("Ends at \(end.formatted(date: .omitted, time: .shortened))")
            } else {
                Text(" ")
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.secondary)
        .frame(height: 18)
    }

    /// One round button: Start, or Stop (which keeps the time left). Commitment Mode turns off Stop.
    private var startStop: some View {
        let running = c.state == .running
        let combo = (c.settings.hotkeys[.toggleTimer] ?? HotkeyAction.toggleTimer.defaultCombo).display
        let keys = c.settings.enableGlobalHotkeys ? "Space, or \(combo) from any app" : "Space"
        return Button { c.toggle() } label: {
            IconView(running ? .stop : .play, size: 26, weight: 2)
                .offset(x: running ? 0 : 1.5)   // a triangle looks centred a little toward its tip
        }
        .buttonStyle(RoundButtonStyle(fill: onBreak ? .white : tint, ink: onBreak ? tint : .white))
        .disabled(running && !c.canStop)
        .opacity(running && !c.canStop ? 0.5 : 1)
        .help(running ? (c.canStop ? "Stop (\(keys))" : "Commitment Mode is on") : "Start (\(keys))")
        .accessibilityLabel(running ? "Stop" : "Start")
    }
}

/// The timer's round Start and Stop button: a solid circle, white on the session colour, or the
/// break's colour on white during a break. It sinks a little while pressed.
private struct RoundButtonStyle: ButtonStyle {
    let fill: Color
    let ink: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(ink)
            .frame(width: 64, height: 64)
            .background(Circle().fill(fill))
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// An icon button in one of the timer's glass capsules.
private struct HeaderButton: View {
    let icon: Icon
    let label: String
    let help: String
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            IconView(icon, size: 16, weight: 1.7)
                .frame(width: 32, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(isEnabled ? 1 : 0.35)
        .help(help)
        .accessibilityLabel(label)
    }
}

private extension View {
    func headerCapsule() -> some View {
        padding(.horizontal, 3).glassCapsule(tint: nil, fallbackFill: Color.primary.opacity(0.07), interactive: false)
    }
}

/// With global shortcuts off, a link to turn them on: the app is meant to be used from the
/// keyboard, without opening this window.
struct ShortcutHint: View {
    @ObservedObject var c: TimerController

    var body: some View {
        Button("Turn on global shortcuts to use the timer from any app") {
            MainRoute.shared.go(.settings); SettingsNav.shared.open(.shortcuts)
        }
        .glassLinkButtonStyle()
        .font(.system(size: 11))
    }
}

struct CycleDots: View {
    @ObservedObject var c: TimerController
    /// On the break's colour the dots are white.
    var onColour = false
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<c.cycleLength, id: \.self) { i in
                let done = i < c.position.focusIndex || (i == c.position.focusIndex && c.phase.isBreak)
                let current = i == c.position.focusIndex && !c.phase.isBreak
                let colour = onColour ? Color.white : Theme.accent
                Circle()
                    .fill(done || current ? colour : colour.opacity(onColour ? 0.3 : 0.2))
                    .frame(width: 8, height: 8)
                    .opacity(current && c.state == .pending ? 0.55 : 1)
            }
        }
        .help("\(c.cycleProgress) of \(c.cycleLength)")
    }
}

/// The centre of the timer: the session's tag as a chip. Its menu lists the tags; T opens it.
///
/// The menu is built in AppKit because macOS 27 hides menu item images unless the item
/// asks to show them, and a SwiftUI menu can't ask: its colour dots would be lost.
struct SessionMenu: View {
    @ObservedObject var c: TimerController
    @ObservedObject var route: MainRoute
    @StateObject private var anchor = MenuAnchor()

    var body: some View {
        Button { anchor.popUp(Self.menu(c)) } label: { chip }
            .buttonStyle(.plain)
            .background(MenuAnchorView(anchor: anchor))
            .fixedSize()
            .disabled(c.isLocked)
            .help(c.isLocked ? "Commitment Mode is on" : "Choose a tag (T)")
            .onChange(of: route.tagMenuRequests) { if !c.isLocked { anchor.popUp(Self.menu(c)) } }
    }

    private var chip: some View {
        let tag = c.selectedTag
        return HStack(spacing: 6) {
            TagDot(color: tag?.color)
            Text(tag?.title ?? "No Tag")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(tag == nil ? Color.secondary : Color.primary)
                .lineLimit(1)
                .truncationMode(.tail)
                .frame(maxWidth: 200)
            IconView(.chevronDown, size: 12, weight: 1.6).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 5)
        .glassCapsule(tint: tag?.color, fallbackFill: (tag?.color ?? Color.secondary).opacity(tag == nil ? 0.1 : 0.15),
                      interactive: !c.isLocked)
        .contentShape(Capsule())
        .opacity(c.isLocked ? 0.6 : 1)
    }

    /// The tags with their colours, and a check on the one in use, then Manage Tags. Picking a
    /// tag while a session runs keeps its time; the session is recorded under the new tag.
    /// Also opened from the menu bar icon (the "Choose tag" shortcut).
    static func menu(_ c: TimerController) -> NSMenu {
        let m = NSMenu()
        m.addItem(.sectionHeader(title: "Tag"))
        for t in [nil] + c.tags.map(Optional.some) {
            let i = ClosureMenuItem(title: t?.title ?? "No Tag", keyEquivalent: "") { c.selectTag(t?.id) }
            i.image = MenuDot.image(t?.color)
            if #available(macOS 27, *) { i.preferredImageVisibility = .visible }
            i.state = c.selectedTagID == t?.id ? .on : .off
            i.isEnabled = !c.isLocked
            m.addItem(i)
        }
        m.addItem(.separator())
        m.addItem(ClosureMenuItem(title: "Manage Tags…", keyEquivalent: "") {
            WindowManager.shared.showSettings(); SettingsNav.shared.open(.tags)
        })
        return m
    }
}

/// The view a menu opens from, for menus built in AppKit.
@MainActor final class MenuAnchor: ObservableObject {
    weak var view: NSView?

    /// Opens the menu just under the view, lined up with its left edge, like a pull-down menu.
    func popUp(_ menu: NSMenu) {
        guard let v = view else { return }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: v.isFlipped ? v.bounds.maxY + 4 : -4), in: v)
    }
}

/// Puts an empty AppKit view behind a SwiftUI control, so a menu can open from it.
struct MenuAnchorView: NSViewRepresentable {
    let anchor: MenuAnchor
    func makeNSView(context: Context) -> NSView {
        let v = NSView()
        anchor.view = v
        return v
    }
    func updateNSView(_ v: NSView, context: Context) { anchor.view = v }
}

/// Small coloured circles for menu items, which show images but not shapes.
/// Without a colour the circle is an outline.
enum MenuDot {
    static func image(_ color: Color?, diameter: CGFloat = 10) -> NSImage {
        let img = NSImage(size: NSSize(width: diameter, height: diameter), flipped: false) { r in
            if let color {
                NSColor(color).setFill()
                NSBezierPath(ovalIn: r).fill()
            } else {
                NSColor.secondaryLabelColor.setStroke()
                let p = NSBezierPath(ovalIn: r.insetBy(dx: 0.75, dy: 0.75))
                p.lineWidth = 1.5
                p.stroke()
            }
            return true
        }
        img.isTemplate = false
        return img
    }
}

struct FullscreenBreakView: View {
    @ObservedObject var c: TimerController
    var body: some View {
        ZStack {
            BreakBackgroundView(phase: c.phase, style: c.settings.colors.breakBackground)
            VStack(spacing: 18) {
                Text(c.phase.title).font(.system(size: 28, weight: .medium)).foregroundStyle(.white.opacity(0.85))
                Text(formatTime(c.remaining)).font(.system(size: 120, weight: .light)).monospacedDigit().foregroundStyle(.white)
                Text("Step away from the screen. Stretch, breathe, drink some water.")
                    .font(.system(size: 16)).foregroundStyle(.white.opacity(0.75))
                HStack(spacing: 14) {
                    Button(c.state == .running ? "Pause" : "Resume") { c.toggle() }
                    if c.canSkip { Button("Skip break") { c.skip() } }
                    Button("Close") { WindowManager.shared.closeFullscreenBreak() }
                }
                .controlSize(.large)
                .clearGlassButtonStyle()
                .environment(\.colorScheme, .dark)   // the break screen is always dark: white labels in light mode too
                .padding(.top, 10)
            }
        }
        .ignoresSafeArea()
    }
}

/// The full-screen break's background, in the style chosen in Settings → Colours. Made from the
/// break's colour (or a fixed palette): white text reads on all of them (at least 4.5:1, see Theme).
/// A new style, animated or not, is one more case here and in `BreakBackground`.
struct BreakBackgroundView: View {
    let phase: Phase
    let style: BreakBackground

    var body: some View {
        let g = Theme.breakScreenGradient(for: phase)
        switch style {
        case .waves:
            ZStack {
                LinearGradient(colors: [g.top.color, g.bottom.color], startPoint: .top, endPoint: .bottom)
                WavesBackground().opacity(0.25)
            }
        case .gradient:
            LinearGradient(colors: [g.top.color, g.bottom.color], startPoint: .top, endPoint: .bottom)
        case .solid:
            if let solid = Theme.breakScreenSolid(for: phase) { solid.color } else { Color(nsColor: Theme.nsColor(for: phase)) }
        }
    }
}

struct WavesBackground: View {
    var body: some View {
        GeometryReader { g in
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Path { p in
                        let h = g.size.height, w = g.size.width, y0 = h * (0.55 + 0.12 * Double(i))
                        p.move(to: CGPoint(x: 0, y: y0))
                        p.addCurve(to: CGPoint(x: w, y: y0 - 40), control1: CGPoint(x: w * 0.3, y: y0 - 120), control2: CGPoint(x: w * 0.7, y: y0 + 80))
                        p.addLine(to: CGPoint(x: w, y: h)); p.addLine(to: CGPoint(x: 0, y: h)); p.closeSubpath()
                    }
                    .fill(Color.white.opacity(0.12 + 0.06 * Double(i)))
                }
            }
        }
    }
}
