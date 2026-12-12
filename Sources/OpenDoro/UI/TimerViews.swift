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
        .id(route.tab)
        .transition(.page(forward: route.forward))
        .animation(Motion.page, value: route.tab)
        .frame(width: WindowManager.width)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(breakFill ? Color(nsColor: Theme.nsColor(for: c.phase)) : Color(nsColor: .windowBackgroundColor))
        .animation(Motion.phase, value: breakFill)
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

    // The layout follows Flow's: a quiet header, then the name, the time, the cycle and the button,
    // with the time in the optical middle and generous room below the button.
    var body: some View {
        VStack(spacing: 0) {
            header
            title.padding(.top, 14)
            timeLabel
            CycleDots(c: c, onColour: onBreak).padding(.top, 2)
            playPause.padding(.top, 22)
            if !c.settings.enableGlobalHotkeys && !onBreak {
                ShortcutHint(c: c).padding(.top, 14)
            }
        }
        .padding(.bottom, 38)
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .reportsPageHeight()
        .foregroundStyle(onBreak ? Color.white : Color.primary)
        // On the break's colour the secondary text is the light kind. (The header's glass is
        // light, as in Flow: see headerCapsule.)
        .environment(\.colorScheme, onBreak ? .dark : colorScheme)
        .onChange(of: route.opened) { chipFocused = true }
    }

    @Environment(\.colorScheme) private var colorScheme

    // MARK: Top bar

    /// A small grey × at the left closes the window, where a close button usually is. At the right,
    /// glass capsules as tall as a toolbar's: Skip and Reset Cycle, then Statistics, Settings and More.
    private var header: some View {
        HStack(spacing: 8) {
            CloseButton(onBreak: onBreak, tint: tint)
            Spacer()
            HStack(spacing: 0) {
                HeaderButton(icon: .chevronRight, label: "Skip", help: c.canSkip ? (onBreak ? "Skip break" : "Skip session") : "Commitment Mode is on") { c.skip() }
                    .disabled(!c.canSkip)
                HeaderButton(icon: .reset, label: "Reset Cycle", help: "Reset Cycle (⌘R): back to the first session") { c.restartCycle() }
                    .disabled(!c.canRestartCycle)
            }
            .headerCapsule(onBreak: onBreak, scheme: colorScheme)
            HStack(spacing: 0) {
                HeaderButton(icon: .chart, label: "Statistics", help: "Statistics (⌘2)") { route.go(.statistics) }
                HeaderButton(icon: .settings, label: "Settings", help: "Settings (⌘,)") { route.go(.settings) }
                HeaderButton(icon: .more, label: "More", help: "More") { moreAnchor.popUp(moreMenu) }
                    .background(MenuAnchorView(anchor: moreAnchor))
            }
            .headerCapsule(onBreak: onBreak, scheme: colorScheme)
        }
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .padding(.top, 8)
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

    /// What's on, in plain text as in Flow: the session's tag (a click or T opens the tag menu),
    /// or the break's name.
    @ViewBuilder private var title: some View {
        if onBreak {
            Text(c.phase.title)
                .font(.system(size: 20))
                .foregroundStyle(.white)
                .frame(height: 26)
        } else {
            SessionMenu(c: c, route: route).focused($chipFocused).frame(height: 26)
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

    /// Large digits at the regular weight, as in Flow (and at its size, 75 points), that keep
    /// their width as they count. Smaller with hours ("1:30:00"). The end time is in the tooltip.
    private var timeText: some View {
        Text(formatTime(c.remaining))
            .font(.system(size: c.remaining >= 3600 ? 57 : 75))
            .monospacedDigit()
            .foregroundStyle(onBreak ? Color.white : Color.primary)
            .opacity(c.state == .paused ? 0.6 : 1)
            .animation(Motion.state, value: c.state)
            .frame(height: 80)
            .help(endsAt)
    }

    private var endsAt: String {
        if c.state == .paused { return "Paused. Click to change the duration." }
        if let end = c.willCompleteAt { return "Ends at \(end.formatted(date: .omitted, time: .shortened)). Click to change the duration." }
        return "Click to change the duration."
    }

    /// One round button, Play or Pause, as in Flow: the phase's colour, softly. Pause keeps the time
    /// left. Commitment Mode turns off Pause.
    private var playPause: some View {
        let running = c.state == .running
        let combo = (c.settings.hotkeys[.toggleTimer] ?? HotkeyAction.toggleTimer.defaultCombo).display
        let keys = c.settings.enableGlobalHotkeys ? "Space, or \(combo) from any app" : "Space"
        return Button { c.toggle() } label: {
            IconView(running ? .pause : .play, size: 22)
                // Play turns into Pause and back, as the system's own buttons do.
                .contentTransition(Motion.reduceMotion ? .opacity : .symbolEffect(.replace))
                .offset(x: running ? 0 : 1.5)   // a triangle looks centred a little toward its tip
                .animation(Motion.state, value: running)
        }
        .buttonStyle(RoundButtonStyle(fill: onBreak ? Color.white.opacity(0.22) : tint.opacity(0.2),
                                      ink: onBreak ? .white : Theme.textColor(for: c.phase)))
        .disabled(running && !c.canStop)
        .opacity(running && !c.canStop ? 0.5 : 1)
        .help(running ? (c.canStop ? "Pause (\(keys))" : "Commitment Mode is on") : (c.state == .paused ? "Resume (\(keys))" : "Start (\(keys))"))
        .accessibilityLabel(running ? "Pause" : "Start")
    }
}

/// The timer's round Play and Pause button: a soft circle of the phase's colour. It sinks a little
/// while pressed.
private struct RoundButtonStyle: ButtonStyle {
    let fill: Color
    let ink: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(ink)
            .frame(width: 46, height: 46)
            .background(Circle().fill(fill))
            .contentShape(Circle())
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(Motion.press, value: configuration.isPressed)
    }
}

/// The small × at the top left. Like a window's close button, it brightens while the pointer is
/// over it and dims while pressed.
private struct CloseButton: View {
    let onBreak: Bool
    let tint: Color

    var body: some View {
        Button { WindowManager.shared.hideMainWindow() } label: { EmptyView() }
            .buttonStyle(Face(onBreak: onBreak, tint: tint))
            .help("Close (Esc)")
            .accessibilityLabel("Close")
    }

    private struct Face: ButtonStyle {
        let onBreak: Bool
        let tint: Color
        func makeBody(configuration: Configuration) -> some View { Disc(pressed: configuration.isPressed, onBreak: onBreak, tint: tint) }
    }

    private struct Disc: View {
        let pressed: Bool
        let onBreak: Bool
        let tint: Color
        @StateObject private var hover = Local(false)
        @ObservedObject private var preview = HoverPreview.shared
        var body: some View {
            let lit = hover.value || preview.on
            Image(systemName: Icon.closeFill.symbol)
                .font(.system(size: 16))
                .symbolRenderingMode(.palette)
                // On a break, as in Flow: a translucent white disc, the × cut out in the break's colour.
                .foregroundStyle(onBreak ? tint : Color.white,
                                 onBreak ? Color.white.opacity(lit ? 0.62 : 0.45)
                                         : Color(nsColor: lit ? .secondaryLabelColor : .tertiaryLabelColor))
                .opacity(pressed ? 0.7 : 1)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
                .onHover { h in withAnimation(Motion.easeOut(0.14)) { hover.value = h } }
                .animation(Motion.easeOut(0.1), value: pressed)
        }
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
            IconView(icon, size: 22)   // a little larger than the default, as Flow's are
                .frame(width: 36, height: 36)
                .contentShape(Rectangle())
        }
        // Like a toolbar button: a round tint behind it on hover, deeper while pressed.
        .buttonStyle(.hoverCircle)
        .opacity(isEnabled ? 1 : 0.35)
        .help(help)
        .accessibilityLabel(label)
    }
}

private extension View {
    /// Native Liquid Glass behind a group of header buttons, which shimmers as you press it. On a
    /// break it's the light kind, as in Flow, with dark icons: on the break's colour it reads as a
    /// pale wash of that colour. Otherwise it follows Light or Dark mode.
    func headerCapsule(onBreak: Bool, scheme: ColorScheme) -> some View {
        self
            .foregroundStyle(onBreak ? Color.black.opacity(0.82) : Color.primary)
            .glassCapsule(tint: nil, fallbackFill: Color.primary.opacity(0.07), interactive: true)
            .environment(\.colorScheme, onBreak ? .light : scheme)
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

/// The cycle, as in Flow: a dot for each session, filled once it's done; the session on now is a
/// small bar that fills as its time runs.
struct CycleDots: View {
    @ObservedObject var c: TimerController
    /// On the break's colour the dots are white.
    var onColour = false
    private static let dot: CGFloat = 11
    private static let bar: CGFloat = 38

    var body: some View {
        let colour = onColour ? Color.white : Theme.accent
        let track = colour.opacity(onColour ? 0.3 : 0.22)
        HStack(spacing: 5) {
            ForEach(0..<c.cycleLength, id: \.self) { i in
                let done = i < c.position.focusIndex || (i == c.position.focusIndex && c.phase.isBreak)
                if i == c.position.focusIndex && !c.phase.isBreak {
                    ZStack(alignment: .leading) {
                        Capsule().fill(track)
                        Capsule().fill(colour)
                            .frame(width: max(Self.dot, Self.bar * min(1, max(0, c.progress))))
                            .opacity(c.state == .pending ? 0 : 1)
                    }
                    .frame(width: Self.bar, height: Self.dot)
                } else {
                    Circle().fill(done ? colour : track).frame(width: Self.dot, height: Self.dot)
                }
            }
        }
        .animation(Motion.phase, value: c.position.focusIndex)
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
            .buttonStyle(.hoverCapsule)
            .background(MenuAnchorView(anchor: anchor))
            .fixedSize()
            .disabled(c.isLocked)
            .help(c.isLocked ? "Commitment Mode is on" : "Choose a tag (T)")
            .onChange(of: route.tagMenuRequests) { if !c.isLocked { anchor.popUp(Self.menu(c)) } }
    }

    /// The tag's name, or "Session" without one, in plain text.
    private var chip: some View {
        Text(c.selectedTag?.title ?? Phase.focus.title)
            .font(.system(size: 20))
            .lineLimit(1)
            .truncationMode(.tail)
            .frame(maxWidth: 300)
            .padding(.horizontal, 12)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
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
