import AppKit
import SwiftUI

/// Settings → Colours: the colour of sessions, short breaks and long breaks (the timer, the menu bar
/// icon, buttons and charts), the full-screen break's background, and when the menu bar icon is coloured.
struct ColorsPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Colours", onBack: nav.back) {
            preview

            ForEach(Phase.allCases) { p in
                SettingsSection(title: p.title, footer: p == .focus ? "Also used for buttons, switches and Statistics." : nil) {
                    ColorChoiceRow(choice: binding(p))
                }
            }

            SettingsSection(title: "Full-screen break",
                            footer: "Match Break uses the colour of the break that's on. Solid is one flat colour, the same as the window during a break. Text stays readable on every background.") {
                SelectionRow(title: "Background", selection: $c.settings.colors.breakBackground,
                             options: BreakBackground.allCases) { $0.title }
                BreakScreenPicker(c: c, selection: $c.settings.colors.breakScreen)
            }

            SettingsSection(title: "Menu bar") {
                SelectionRow(title: "Coloured Icon", icon: .menuBar, selection: $c.settings.menuBarColoring,
                             options: MenuBarColoring.allCases) { $0.title }
            }

            SettingsSection(footer: "Colours you pick are made lighter or darker where needed, keeping their hue, so text and buttons stay readable in light and dark mode.") {
                StandardRow(title: "Reset to Defaults", chevron: false) { c.settings.colors = PhaseColors() }
                    .disabled(c.settings.colors == PhaseColors())
            }
        }
    }

    private func binding(_ p: Phase) -> Binding<ColorChoice> {
        Binding(get: { c.settings.colors[p] }, set: { c.settings.colors[p] = $0 })
    }

    /// The three phases as they'll look in the window: a session on the window's own background with
    /// its Start button in the session colour, and each break filling the window with its colour.
    private var preview: some View {
        HStack(spacing: 10) {
            ForEach(Phase.allCases) { p in
                VStack(spacing: 6) {
                    VStack(spacing: 6) {
                        Text("\(c.durations.minutes(for: p)):00")
                            .font(.system(size: 20, weight: .semibold)).monospacedDigit()
                            .foregroundStyle(p.isBreak ? Color.white : Color.primary)
                        IconView(.play, size: 9, weight: 2).foregroundStyle(.white).offset(x: 1)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(p.isBreak ? Color.white.opacity(0.28) : Theme.color(for: p)))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(p.isBreak ? Theme.color(for: p) : Color(nsColor: .windowBackgroundColor)))
                    Text(p.title).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(p.title): \(c.settings.colors[p].title)")
            }
        }
        .padding(12)
        .cardSurface()
    }
}

/// The swatches, macOS Accent and Custom, which opens the colour panel. A ring marks the one in use.
struct ColorChoiceRow: View {
    @Binding var choice: ColorChoice
    private static let size: CGFloat = 20

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Colour").font(.system(size: 13))
                Spacer()
                Text(choice.title).font(.system(size: 13)).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: Self.size + 6), spacing: 4)], alignment: .leading, spacing: 8) {
                ForEach(ColorChoice.Swatch.allCases) { s in
                    swatch(.swatch(s), help: s.title) { Circle().fill(RGB(hex: s.base).color) }
                }
                swatch(.system, help: "macOS Accent: follows the accent colour in System Settings") {
                    Circle().fill(AngularGradient(colors: [.red, .orange, .yellow, .green, .blue, .purple, .pink, .red], center: .center))
                }
                custom
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }

    private func swatch<S: View>(_ value: ColorChoice, help: String, @ViewBuilder _ face: () -> S) -> some View {
        Button { choice = value } label: { cell(face(), on: choice == value) }
            .buttonStyle(.plain)
            .help(help)
            .accessibilityLabel(value.title)
            .accessibilityAddTraits(choice == value ? .isSelected : [])
    }

    /// Custom: the colour picked, or an outline with a plus before one is. Opens the colour panel.
    private var custom: some View {
        let picked: RGB? = { if case .custom(let hex) = choice { return RGB(hexString: hex) } else { return nil } }()
        return Button {
            ColorPanel.shared.open(starting: choice.base) { choice = .custom($0.hexString) }
        } label: {
            cell(Group {
                if let picked {
                    Circle().fill(picked.color)
                } else {
                    Circle().strokeBorder(Color.secondary, style: StrokeStyle(lineWidth: 1.2, dash: [3, 2]))
                        .overlay(IconView(.plus, size: 11, weight: 1.8).foregroundStyle(.secondary))
                }
            }, on: picked != nil)
        }
        .buttonStyle(.plain)
        .help("Custom colour…")
        .accessibilityLabel("Custom colour")
        .accessibilityAddTraits(picked != nil ? .isSelected : [])
    }

    private func cell<S: View>(_ face: S, on: Bool) -> some View {
        face
            .frame(width: Self.size, height: Self.size)
            .overlay(Circle().strokeBorder(Color.primary.opacity(on ? 0.85 : 0), lineWidth: 2).padding(-3.5))
            .frame(width: Self.size + 6, height: Self.size + 6)
            .contentShape(Circle())
    }
}

/// The system colour panel, reporting each colour picked to whoever opened it last.
@MainActor
final class ColorPanel: NSObject {
    static let shared = ColorPanel()
    private var onPick: ((RGB) -> Void)?

    func open(starting: RGB, onPick: @escaping (RGB) -> Void) {
        let p = NSColorPanel.shared
        self.onPick = nil   // setting the colour below shouldn't count as a pick
        p.showsAlpha = false
        p.color = starting.ns
        p.setTarget(self)
        p.setAction(#selector(changed(_:)))
        p.isContinuous = true
        self.onPick = onPick
        p.orderFront(nil)
    }

    @objc private func changed(_ sender: NSColorPanel) {
        if let rgb = RGB(sender.color) { onPick?(rgb) }
    }
}

/// The full-screen break's background: Match Break, or one of the fixed palettes.
struct BreakScreenPicker: View {
    @ObservedObject var c: TimerController
    @Binding var selection: BreakScreenPalette

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 64), spacing: 10)], alignment: .leading, spacing: 10) {
            ForEach(BreakScreenPalette.allCases) { p in
                Button { selection = p } label: {
                    VStack(spacing: 4) {
                        tile(p)
                            .frame(height: 40)
                            .overlay(Text("5:00").font(.system(size: 11, weight: .light)).monospacedDigit().foregroundStyle(.white))
                            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .strokeBorder(Color.primary.opacity(selection == p ? 0.85 : 0), lineWidth: 2).padding(-3))
                        Text(p.title).font(.system(size: 11)).foregroundStyle(selection == p ? .primary : .secondary).lineLimit(1)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(p.title)
                .accessibilityAddTraits(selection == p ? .isSelected : [])
            }
        }
        .padding(12)
    }

    /// What each choice looks like, in the chosen background; Match Break shows the short break's colour.
    @ViewBuilder private func tile(_ p: BreakScreenPalette) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let g = p.fixed ?? Theme.matchGradient(for: c.settings.colors.shortBreak)
        switch c.settings.colors.breakBackground {
        case .solid: shape.fill(p.fixed.map { $0.bottom.color } ?? Theme.color(for: .shortBreak))
        case .gradient: shape.fill(LinearGradient(colors: [g.top.color, g.bottom.color], startPoint: .top, endPoint: .bottom))
        case .waves:
            shape.fill(LinearGradient(colors: [g.top.color, g.bottom.color], startPoint: .top, endPoint: .bottom))
                .overlay(WavesBackground().opacity(0.25).clipShape(shape))
        }
    }
}
