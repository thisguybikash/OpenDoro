import SwiftUI

/// The main window's content: the tab chosen in its toolbar, and New Session as a sheet over it.
struct MainView: View {
    @ObservedObject var c: TimerController
    @ObservedObject var route: MainRoute

    var body: some View {
        GeometryReader { geo in
            Group {
                switch route.tab {
                case .timer: TimerCard(c: c, route: route)
                case .statistics: StatisticsView(c: c)
                case .settings: SettingsView(c: c)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .sheet(isPresented: $route.showingNewSession) {
                // As tall as it needs, but inside the window; its form scrolls if the window is short.
                NewSessionPage(c: c, onDone: { route.showingNewSession = false })
                    .frame(width: NewSessionPage.sheetWidth,
                           height: min(NewSessionPage.idealHeight, max(400, geo.size.height - 20)))
                    .tint(Theme.accent)
            }
        }
        .frame(minWidth: WindowManager.mainMinSize.width, maxWidth: .infinity,
               minHeight: WindowManager.mainMinSize.height, maxHeight: .infinity)
        .tint(Theme.accent)
    }
}

/// Timer card, after Clock's timer: the session's tag as a chip with the title under it, the time
/// inside a ring that empties as the time runs out, the end time, the cycle dots, then Skip and
/// Start/Stop. Presets and recent sessions are listed under it.
struct TimerCard: View {
    @ObservedObject var c: TimerController
    @ObservedObject var route: MainRoute
    /// With keyboard navigation on, focus starts on the chip when the window opens (see WindowManager).
    @FocusState private var chipFocused: Bool
    private var tint: Color { Theme.color(for: c.phase) }
    private static let ringSize: CGFloat = 220
    private static let ringWidth: CGFloat = 6

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 0) {
                SessionMenu(c: c).focused($chipFocused)
                subtitle.padding(.top, 4)
                ring.padding(.top, 16)
                cycleControls.padding(.top, 14)
                controls.padding(.top, 22)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            // The timer stays in place; the list under it scrolls.
            PresetList(c: c).padding(.top, 20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .windowBackgroundColor))
        .onChange(of: route.opened) { chipFocused = true }
    }

    /// Under the chip: the title, or "Session" when there's none. A break shows its name.
    private var subtitle: some View {
        Text(c.phase.isBreak ? c.phase.title : c.setup.cleanTitle ?? Phase.focus.title)
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, 20)
            .frame(height: 18)
    }

    /// The time left, inside a ring in the phase's colour. The ring is full before Start and
    /// empties as the time runs out. The end time sits under the time, which stays centred.
    private var ring: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.08), lineWidth: Self.ringWidth)
            Circle()
                .trim(from: 0, to: max(0, 1 - c.progress))
                .stroke(tint, style: StrokeStyle(lineWidth: Self.ringWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            timeLabel
            endLine.offset(y: 50)
        }
        .frame(width: Self.ringSize, height: Self.ringSize)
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
                Button("Custom…") { WindowManager.shared.showSettings(); SettingsNav.shared.open(.customDurations) }
            } label: { timeText }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("Change duration")
        }
    }

    /// Smaller when there are hours ("1:30:00"), so the time stays inside the ring.
    private var timeText: some View {
        Text(formatTime(c.remaining))
            .font(.system(size: c.remaining >= 3600 ? 46 : 60, weight: .thin))
            .monospacedDigit()
            .foregroundStyle(c.state == .paused ? Color.secondary : Color.primary)
    }

    /// When a running timer ends, or that it's stopped. Nothing before Start.
    @ViewBuilder private var endLine: some View {
        Group {
            if c.state == .paused {
                Text("Paused")
            } else if let end = c.willCompleteAt {
                Text("Ends at \(end.formatted(date: .omitted, time: .shortened))")
            }
        }
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.secondary)
    }

    private var cycleControls: some View {
        HStack(spacing: 12) {
            Button { c.previous() } label: { IconView(.chevronLeft, size: 16, weight: 1.6) }
                .cycleButtonStyle(enabled: c.canNavigate)
                .disabled(!c.canNavigate)
                .help("Previous session")
            CycleDots(c: c)
            Button { c.next() } label: { IconView(.chevronRight, size: 16, weight: 1.6) }
                .cycleButtonStyle(enabled: c.canNavigate)
                .disabled(!c.canNavigate)
                .help("Next session")
        }
        .font(.system(size: 10, weight: .bold))
    }

    /// Skip moves a session on to its break, or ends a break and starts the next session.
    /// Stop keeps the time left. Commitment Mode turns off what it blocks.
    private var controls: some View {
        let running = c.state == .running
        return HStack(spacing: 12) {
            Button { c.skip() } label: { Text("Skip").frame(maxWidth: .infinity) }
                .glassButtonStyle()
                .disabled(!c.canSkip)
                .help(c.canSkip ? (c.phase.isBreak ? "Skip break" : "Skip session") : "Commitment Mode is on")
            Button { c.toggle() } label: { Text(running ? "Stop" : "Start").frame(maxWidth: .infinity) }
                .glassButtonStyle(prominent: true)
                .tint(tint)
                .disabled(running && !c.canStop)
                .help(running ? (c.canStop ? "Stop" : "Commitment Mode is on") : "Start")
        }
        .controlSize(.extraLarge)
        .buttonBorderShape(.capsule)
        .frame(width: 280)
    }
}

struct CycleDots: View {
    @ObservedObject var c: TimerController
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<c.cycleLength, id: \.self) { i in
                let done = i < c.position.focusIndex || (i == c.position.focusIndex && c.phase.isBreak)
                let current = i == c.position.focusIndex && !c.phase.isBreak
                Circle()
                    .fill(done || current ? Theme.accent : Theme.accent.opacity(0.2))
                    .frame(width: 8, height: 8)
                    .overlay(Circle().strokeBorder(Theme.accent, lineWidth: current && c.state == .pending ? 0 : 0))
                    .opacity(current && c.state == .pending ? 0.55 : 1)
            }
        }
        .help("\(c.cycleProgress) of \(c.cycleLength)")
    }
}

/// The centre of the timer: the session's tag as a chip. Its menu lists presets,
/// recents and tags, and opens New Session.
///
/// The menu is built in AppKit because macOS 27 hides menu item images unless the item
/// asks to show them, and a SwiftUI menu can't ask: its colour dots would be lost.
struct SessionMenu: View {
    @ObservedObject var c: TimerController
    @StateObject private var anchor = MenuAnchor()

    var body: some View {
        Button { anchor.popUp(Self.menu(c)) } label: { chip }
            .buttonStyle(.plain)
            .background(MenuAnchorView(anchor: anchor))
            .fixedSize()
            .disabled(c.isLocked)
            .help(c.isLocked ? "Commitment Mode is on" : "Choose a preset, a recent session or a tag")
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

    /// Presets, recents and tags, each with its tag's colour, then New Session and the
    /// settings pages. A check marks what the timer is using.
    static func menu(_ c: TimerController) -> NSMenu {
        let m = NSMenu()
        func section(_ title: String) {
            if !m.items.isEmpty { m.addItem(.separator()) }
            m.addItem(.sectionHeader(title: title))
        }
        func item(_ title: String, color: Color?, on: Bool, _ action: @escaping @MainActor () -> Void) {
            let i = ClosureMenuItem(title: title, keyEquivalent: "", action: action)
            i.image = MenuDot.image(color)
            if #available(macOS 27, *) { i.preferredImageVisibility = .visible }
            i.state = on ? .on : .off
            m.addItem(i)
        }
        // A preset or recent starts when the timer is idle, or switches the session in progress to it.
        func preset(_ p: Preset) {
            item("\(p.name(tags: c.tags)) · \(p.durations.focusMinutes) min", color: c.tags.first { $0.id == p.tagID }?.color,
                 on: c.setup.presetID == p.id) { c.choosePreset(p.id) }
        }
        if !c.pinnedPresets.isEmpty { section("Presets"); c.pinnedPresets.forEach(preset) }
        if !c.recentPresets.isEmpty { section("Recents"); c.recentPresets.forEach(preset) }
        // Just a tag, with the default durations.
        section("Tags")
        for t in [nil] + c.tags.map(Optional.some) {
            item(t?.title ?? "No Tag", color: t?.color, on: !c.presetActive && c.selectedTagID == t?.id) { c.selectTag(t?.id) }
        }
        m.addItem(.separator())
        m.addItem(ClosureMenuItem(title: "New Session…", keyEquivalent: "n") { WindowManager.shared.showNewSession() })
        m.addItem(ClosureMenuItem(title: "Manage Presets…", keyEquivalent: "") {
            WindowManager.shared.showSettings(); SettingsNav.shared.open(.presets)
        })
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
private struct MenuAnchorView: NSViewRepresentable {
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

struct MiniView: View {
    @ObservedObject var c: TimerController
    var body: some View {
        HStack(spacing: 10) {
            Button { c.toggle() } label: {
                IconView(c.state == .running ? .stop : .play, size: 15, weight: 1.6)
                    .foregroundStyle(Theme.color(for: c.phase))
                    .offset(x: c.state == .running ? 0 : 1)   // a triangle looks centred a point toward its tip
                    .frame(width: 28, height: 28)
                    .glassCircle(fallbackFill: Theme.color(for: c.phase).opacity(0.14))
            }
            .buttonStyle(.plain)
            .disabled(c.state == .running && !c.canStop)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.label).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Text(formatTime(c.remaining)).font(.system(size: 20, weight: .medium)).monospacedDigit()
            }
            Spacer()
            Button { WindowManager.shared.showMainWindow() } label: { IconView(.fullScreen, size: 15) }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Open main window")
        }
        .padding(.horizontal, 12)
        .padding(.top, 22)
        .frame(width: 200, height: 64)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

private extension View {
    /// Previous and next session: small glass circles on macOS 26; dimmed plain chevrons before.
    @ViewBuilder func cycleButtonStyle(enabled: Bool) -> some View {
        if #available(macOS 26, *) {
            glassIconButtonStyle().controlSize(.small).foregroundStyle(.secondary)
        } else {
            buttonStyle(.plain).opacity(enabled ? 0.6 : 0.2)
        }
    }

}

struct FullscreenBreakView: View {
    @ObservedObject var c: TimerController
    var body: some View {
        ZStack {
            // Deep indigo at the top to the icon's violet below; white text reads on both (17.6:1, 8.7:1).
            LinearGradient(colors: [Color(hex: "1F0A47"), Color(hex: "5B1FC2")], startPoint: .top, endPoint: .bottom)
            WavesBackground().opacity(0.25)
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
