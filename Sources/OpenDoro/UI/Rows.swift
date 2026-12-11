import AppKit
import SwiftUI

// Row components named after Flow's (StandardRow, ToggleRow, SelectionRow,
// TextFieldRow, TextFieldWithTitleRow): a grouped card of rows with hairline dividers,
// a section header above and an optional description below.

struct SettingsSection<Content: View>: View {
    var title: String?
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 12)
            }
            VStack(spacing: 0) {
                _VariadicView.Tree(DividedLayout()) { content }
            }
            .cardSurface()
            if let footer {
                Text(footer)
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
        }
    }
}

/// Inserts dividers between the rows of a section.
struct DividedLayout: _VariadicView_MultiViewRoot {
    func body(children: _VariadicView.Children) -> some View {
        let last = children.last?.id
        ForEach(children) { child in
            child
            if child.id != last { Divider().padding(.leading, 12) }
        }
    }
}

/// A row's icon: a bare stroke glyph, always the same grey, whatever the row's state.
struct RowIcon: View {
    let icon: Icon
    var body: some View {
        IconView(icon, size: 18)
            .foregroundStyle(.secondary)
            .frame(width: 22, height: 22)
    }
}

struct RowLabel: View {
    let title: String
    var description: String?
    var icon: Icon?

    var body: some View {
        HStack(spacing: 10) {
            if let icon { RowIcon(icon: icon) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13))
                if let description {
                    Text(description).font(.system(size: 11)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}

/// Tappable row with an optional trailing value and a chevron.
struct StandardRow: View {
    let title: String
    var value: String?
    var icon: Icon?
    var chevron = true
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            HStack {
                RowLabel(title: title, icon: icon)
                    .foregroundStyle(role == .destructive ? Color.red : Color.primary)
                Spacer()
                if let value { Text(value).foregroundStyle(.secondary).font(.system(size: 13)) }
                if chevron { IconView(.chevronRight, size: 14).foregroundStyle(.tertiary) }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct ToggleRow: View {
    let title: String
    var description: String?
    var icon: Icon?
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            RowLabel(title: title, description: description, icon: icon)
            Spacer(minLength: 12)
            Toggle("", isOn: $isOn).labelsHidden().toggleStyle(.switch).tint(Theme.accent).controlSize(.small)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(minHeight: 40)
    }
}

struct SelectionRow<T: Hashable>: View {
    let title: String
    var icon: Icon?
    @Binding var selection: T
    let options: [T]
    let label: (T) -> String

    var body: some View {
        HStack {
            RowLabel(title: title, icon: icon)
            Spacer()
            Picker("", selection: $selection) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .tint(Theme.accentText)   // the menu shows its value in the tint, so it needs text contrast
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
    }
}

struct TextFieldRow: View {
    let placeholder: String
    @Binding var text: String
    var onSubmit: () -> Void = {}

    var body: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(.system(size: 13))
            .onSubmit(onSubmit)
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
    }
}

struct TextFieldWithTitleRow: View {
    let title: String
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack {
            Text(title).font(.system(size: 13))
            TextField(placeholder, text: $text).textFieldStyle(.plain).multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
    }
}

struct SliderRow: View {
    let title: String
    var icon: Icon?
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RowLabel(title: title, icon: icon)
            HStack(spacing: 8) {
                IconView(.volumeLow, size: 14).foregroundStyle(.secondary)
                Slider(value: $value, in: 0...1).tint(Theme.accent)
                IconView(.volumeHigh, size: 14).foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
    }
}

/// Page with a back header, used for every settings detail screen.
struct DetailPage<Content: View>: View {
    let title: String
    var onBack: (() -> Void)?
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .glassBar(.top) { header }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    /// The title, with Back at the left: a round glass button on macOS 26, "‹ Back" before.
    private var header: some View {
        ZStack {
            Text(title).font(.system(size: 13, weight: .semibold))
            HStack {
                if let onBack {
                    Button {
                        // A typed number is saved when its field stops editing, so stop first.
                        NSApp.keyWindow?.makeFirstResponder(nil)
                        onBack()
                    } label: { BackLabel() }
                    .glassIconButtonStyle()
                    .keyboardShortcut("[", modifiers: .command)
                    .help("Back")
                }
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .frame(height: 40)
    }
}

/// A chevron in a glass circle on macOS 26; "‹ Back" in the accent colour before.
private struct BackLabel: View {
    var body: some View {
        if #available(macOS 26, *) {
            IconView(.chevronLeft, size: 16, weight: 1.7)
                .accessibilityLabel("Back")
        } else {
            HStack(spacing: 2) { IconView(.chevronLeft, size: 14, weight: 1.6); Text("Back") }
                .foregroundStyle(Theme.accentText)
        }
    }
}

/// A tag's colour as a dot, or an outline when there's no tag.
struct TagDot: View {
    let color: Color?
    var size: CGFloat = 9

    var body: some View {
        Circle()
            .fill(color ?? Color.clear)
            .overlay(Circle().strokeBorder(Color.secondary, lineWidth: color == nil ? 1.2 : 0))
            .frame(width: size, height: size)
    }
}

/// Picks a tag, or none. Each menu item shows the tag's colour.
struct TagPickerRow: View {
    var title = "Tag"
    let tags: [Tag]
    @Binding var selection: UUID?

    var body: some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            Picker("", selection: $selection) {
                label(nil).tag(UUID?.none)
                ForEach(tags) { t in label(t).tag(Optional(t.id)) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .tint(Theme.accentText)   // the menu shows its value in the tint, so it needs text contrast
            .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
    }

    private func label(_ t: Tag?) -> some View {
        Label { Text(t?.title ?? "No Tag") } icon: { Image(nsImage: MenuDot.image(t?.color)) }
    }
}

/// A number of minutes (or sessions): typed in, or changed with the stepper.
struct MinutesRow: View {
    let title: String
    @Binding var minutes: Int
    var range: ClosedRange<Int> = 1...90
    var unit = "min"

    var body: some View {
        HStack(spacing: 4) {
            Text(title).font(.system(size: 13))
            Spacer()
            TextField("", value: clamped, format: .number)
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .frame(width: 44)
            Stepper("", value: clamped, in: range).labelsHidden()
            Text(unit)
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
    }

    private var clamped: Binding<Int> {
        Binding(get: { minutes }, set: { minutes = min(range.upperBound, max(range.lowerBound, $0)) })
    }
}

/// The durations of a session setup, shared by New Session and the preset editor.
struct DurationRows: View {
    @Binding var durations: DurationConfig

    var body: some View {
        MinutesRow(title: "Session", minutes: $durations.focusMinutes)
        MinutesRow(title: "Short Break", minutes: $durations.shortBreakMinutes)
        MinutesRow(title: "Long Break", minutes: $durations.longBreakMinutes)
        MinutesRow(title: "Cycle", minutes: $durations.cycle, range: 1...10,
                   unit: durations.cycle == 1 ? "session" : "sessions")
        ToggleRow(title: "Start Breaks Automatically", isOn: $durations.startBreakAutomatically)
        ToggleRow(title: "Start Sessions Automatically", isOn: $durations.startSessionsAutomatically)
    }
}
