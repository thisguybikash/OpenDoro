import SwiftUI

/// Main timer card (layout follows Flow's MainView: controls top-right, editable title,
/// large time, cycle dots with previous/next, a round start/stop button).
struct MainView: View {
    @ObservedObject var c: TimerController
    @ObservedObject var route: MainRoute

    var body: some View {
        Group {
            if route.showingStatistics {
                StatisticsView(c: c, onBack: { route.showingStatistics = false })
                    .frame(width: 420, height: 560)
            } else {
                TimerCard(c: c, route: route).frame(width: 340, height: 300)
            }
        }
        .tint(Theme.accent)
    }
}

struct TimerCard: View {
    @ObservedObject var c: TimerController
    @ObservedObject var route: MainRoute
    private var tint: Color { Theme.color(for: c.phase) }

    var body: some View {
        VStack(spacing: 0) {
            header.padding(.top, 8)
            Spacer(minLength: 4)
            titleField
            timeLabel
            cycleControls.padding(.top, 2)
            playButton.padding(.top, 14)
            if c.phase.isBreak && c.canSkip {
                Button("Skip break") { c.skip() }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(tint)
                    .padding(.top, 8)
            } else {
                Color.clear.frame(height: 22)
            }
            Spacer(minLength: 6)
        }
        .padding(.horizontal, 14)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var header: some View {
        HStack(spacing: 12) {
            TagMenu(c: c)
            Spacer()
            if c.canRestartCycle {
                iconButton("arrow.counterclockwise", help: "Restart cycle") { c.restartCycle() }
            }
            iconButton("chart.bar", help: "Statistics") { WindowManager.shared.showStatistics() }
            Menu {
                Button("Mini Window") { WindowManager.shared.showMiniWindow() }
                Button("Statistics") { WindowManager.shared.showStatistics() }
                Divider()
                Button("Settings…") { WindowManager.shared.showSettings() }
                Button("How It Works") { WindowManager.shared.showSettings(); SettingsNav.shared.open(.howItWorks) }
                Divider()
                Button("Quit OpenDoro") { NSApp.terminate(nil) }
            } label: {
                Image(systemName: "ellipsis").font(.system(size: 14, weight: .semibold))
            }
            .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            .help("More")
        }
        .foregroundStyle(.secondary)
        .padding(.leading, 64) // clear the window's close button
    }

    private func iconButton(_ name: String, help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Image(systemName: name).font(.system(size: 14, weight: .medium)) }
            .buttonStyle(.plain).help(help)
    }

    private var titleField: some View {
        Group {
            if c.phase.isBreak {
                Text(c.phase.title).font(.system(size: 17, weight: .medium))
            } else {
                TextField("Flow", text: $c.title)
                    .textFieldStyle(.plain)
                    .multilineTextAlignment(.center)
                    .font(.system(size: 17, weight: .medium))
                    .help("Name this session")
            }
        }
        .frame(height: 24)
    }

    private var timeLabel: some View {
        Menu {
            Section("\(c.phase.title) Duration") {
                ForEach(DurationConfig.presetMinutes[c.phase] ?? [], id: \.self) { m in
                    Button("\(m) min") { c.setDuration(minutes: m, for: c.phase) }
                }
            }
            Button("Custom…") { WindowManager.shared.showSettings(); SettingsNav.shared.open(.customDurations) }
        } label: {
            Text(formatTime(c.remaining))
                .font(.system(size: 64, weight: .regular, design: .default))
                .monospacedDigit()
                .foregroundStyle(c.state == .paused ? Color.secondary : Color.primary)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .disabled(c.isLocked)
        .help("Change duration")
    }

    private var cycleControls: some View {
        HStack(spacing: 12) {
            Button { c.previous() } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.plain).disabled(!c.canNavigate).opacity(c.canNavigate ? 0.6 : 0.2)
                .help("Previous session")
            CycleDots(c: c)
            Button { c.next() } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.plain).disabled(!c.canNavigate).opacity(c.canNavigate ? 0.6 : 0.2)
                .help("Next session")
        }
        .font(.system(size: 10, weight: .bold))
    }

    private var playButton: some View {
        let running = c.state == .running
        return Button { c.toggle() } label: {
            Image(systemName: running ? "stop.fill" : "play.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(Circle().fill(tint.opacity(0.14)))
        }
        .buttonStyle(.plain)
        .disabled(running && !c.canStop)
        .opacity(running && !c.canStop ? 0.4 : 1)
        .help(running ? (c.canStop ? "Stop" : "Commitment Mode is on") : "Start")
    }
}

struct CycleDots: View {
    @ObservedObject var c: TimerController
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<c.cycleLength, id: \.self) { i in
                let done = i < c.position.flowIndex || (i == c.position.flowIndex && c.phase.isBreak)
                let current = i == c.position.flowIndex && !c.phase.isBreak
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

struct TagMenu: View {
    @ObservedObject var c: TimerController
    var body: some View {
        Menu {
            Button { c.selectTag(nil) } label: { Label("Untagged", systemImage: c.selectedTagID == nil ? "checkmark" : "") }
            Divider()
            ForEach(c.tags) { t in
                Button { c.selectTag(t.id) } label: {
                    Label(t.title + (t.usePreset ? " (preset)" : ""), systemImage: c.selectedTagID == t.id ? "checkmark" : "circle.fill")
                }
            }
            Divider()
            Button("Manage Tags…") { WindowManager.shared.showSettings(); SettingsNav.shared.open(.tags) }
        } label: {
            HStack(spacing: 5) {
                Circle().fill(c.selectedTag?.color ?? Color.secondary.opacity(0.4)).frame(width: 8, height: 8)
                Text(c.selectedTag?.title ?? "Tag").font(.system(size: 12, weight: .medium))
            }
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .disabled(c.isLocked)
        .help("Select Tag")
    }
}

struct MiniView: View {
    @ObservedObject var c: TimerController
    var body: some View {
        HStack(spacing: 10) {
            Button { c.toggle() } label: {
                Image(systemName: c.state == .running ? "stop.fill" : "play.fill")
                    .foregroundStyle(Theme.color(for: c.phase))
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Theme.color(for: c.phase).opacity(0.14)))
            }
            .buttonStyle(.plain)
            .disabled(c.state == .running && !c.canStop)
            VStack(alignment: .leading, spacing: 0) {
                Text(c.displayTitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                Text(formatTime(c.remaining)).font(.system(size: 20, weight: .medium)).monospacedDigit()
            }
            Spacer()
            Button { WindowManager.shared.showMainWindow() } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }
                .buttonStyle(.plain).foregroundStyle(.secondary).help("Open main window")
        }
        .padding(.horizontal, 12)
        .padding(.top, 22)
        .frame(width: 200, height: 64)
        .background(Color(nsColor: .windowBackgroundColor))
    }
}

struct FullscreenBreakView: View {
    @ObservedObject var c: TimerController
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: "1E3B33"), Color(hex: "3F7363")], startPoint: .top, endPoint: .bottom)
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
