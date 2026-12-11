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
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.06)))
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

struct RowIcon: View {
    let systemImage: String
    var color: Color = Theme.accent
    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 22, height: 22)
            .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(color))
    }
}

struct RowLabel: View {
    let title: String
    var description: String?
    var systemImage: String?
    var iconColor: Color = Theme.accent

    var body: some View {
        HStack(spacing: 10) {
            if let systemImage { RowIcon(systemImage: systemImage, color: iconColor) }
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
    var systemImage: String?
    var iconColor: Color = Theme.accent
    var chevron = true
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            HStack {
                RowLabel(title: title, systemImage: systemImage, iconColor: iconColor)
                    .foregroundStyle(role == .destructive ? Color.red : Color.primary)
                Spacer()
                if let value { Text(value).foregroundStyle(.secondary).font(.system(size: 13)) }
                if chevron { Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(.tertiary) }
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
    var systemImage: String?
    var iconColor: Color = Theme.accent
    @Binding var isOn: Bool

    var body: some View {
        HStack {
            RowLabel(title: title, description: description, systemImage: systemImage, iconColor: iconColor)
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
    var systemImage: String?
    var iconColor: Color = Theme.accent
    @Binding var selection: T
    let options: [T]
    let label: (T) -> String

    var body: some View {
        HStack {
            RowLabel(title: title, systemImage: systemImage, iconColor: iconColor)
            Spacer()
            Picker("", selection: $selection) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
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
    var systemImage: String?
    @Binding var value: Double

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RowLabel(title: title, systemImage: systemImage)
            HStack(spacing: 8) {
                Image(systemName: "speaker.fill").font(.caption).foregroundStyle(.secondary)
                Slider(value: $value, in: 0...1).tint(Theme.accent)
                Image(systemName: "speaker.wave.3.fill").font(.caption).foregroundStyle(.secondary)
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
        VStack(spacing: 0) {
            ZStack {
                Text(title).font(.system(size: 13, weight: .semibold))
                HStack {
                    if let onBack {
                        Button {
                            // A typed number is saved when its field stops editing, so stop first.
                            NSApp.keyWindow?.makeFirstResponder(nil)
                            onBack()
                        } label: {
                            HStack(spacing: 3) { Image(systemName: "chevron.left"); Text("Back") }
                                .foregroundStyle(Theme.accent)
                        }
                        .buttonStyle(.plain)
                        .keyboardShortcut("[", modifiers: .command)
                    }
                    Spacer()
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 40)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) { content }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .background(Color(nsColor: .windowBackgroundColor))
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
