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
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(.leading, 4)
                    .padding(.bottom, 2)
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
    var description: String?
    var value: String?
    var icon: Icon?
    var chevron = true
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        Button(role: role, action: action) {
            HStack {
                RowLabel(title: title, description: description, icon: icon)
                    .foregroundStyle(role == .destructive ? Color.red : Color.primary)
                Spacer()
                if let value { Text(value).foregroundStyle(.secondary).font(.system(size: 13)) }
                if chevron { IconView(.chevronRight, size: 14).foregroundStyle(.tertiary) }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .contentShape(Rectangle())
        }
        .buttonStyle(.hoverRow)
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

/// A row whose value is a tinted pill that opens a menu, as in Flow: no pop-up arrows.
struct PillMenuRow<Items: View>: View {
    let title: String
    var description: String?
    var icon: Icon?
    let value: String
    @ViewBuilder var items: Items

    var body: some View {
        HStack {
            RowLabel(title: title, description: description, icon: icon)
            Spacer(minLength: 12)
            Menu { items } label: { ValuePill(text: value) }
                .menuStyle(.button)
                .buttonStyle(.plain)
                .menuIndicator(.hidden)
                .fixedSize()
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
    }
}

/// A setting's value in a capsule tinted with the session colour.
struct ValuePill: View {
    let text: String
    var dot: Color?? = nil
    @StateObject private var hover = Local(false)
    @ObservedObject private var preview = HoverPreview.shared

    var body: some View {
        HStack(spacing: 5) {
            if let dot { TagDot(color: dot, size: 8) }
            Text(text)
        }
        .font(.system(size: 12, weight: .semibold))
        .foregroundStyle(Theme.accentText)
        .lineLimit(1)
        .padding(.horizontal, 10)
        .padding(.vertical, 4)
        // A little deeper while the pointer is over it, so it reads as something to click.
        .background(Capsule().fill(Theme.accent.opacity(hover.value || HoverPreview.on ? 0.22 : 0.14)))
        .contentShape(Capsule())
        .onHover { h in withAnimation(Motion.easeOut(0.14)) { hover.value = h } }
    }
}

/// Picks one of a list, shown as a pill with a menu. The menu ticks the current choice.
struct SelectionRow<T: Hashable>: View {
    let title: String
    var description: String?
    var icon: Icon?
    @Binding var selection: T
    let options: [T]
    let label: (T) -> String

    var body: some View {
        PillMenuRow(title: title, description: description, icon: icon, value: label(selection)) {
            Picker("", selection: $selection) {
                ForEach(options, id: \.self) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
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

/// A page of the main window: Back and the title at the top left, the page below, which scrolls
/// once the window is as tall as it gets. Used for Statistics, Settings and their pages.
struct DetailPage<Content: View, Trailing: View>: View {
    let title: String
    var onBack: (() -> Void)?
    var trailing: Trailing
    var content: Content

    static var headerHeight: CGFloat { 56 }

    init(title: String, onBack: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing,
         @ViewBuilder content: () -> Content) {
        self.title = title
        self.onBack = onBack
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .padding(.horizontal, 16)
                .padding(.top, 4)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .reportsPageHeight(extra: Self.headerHeight)
        }
        .glassBar(.top) { header }
    }

    /// Back, a round glass button on macOS 26 ("‹ Back" before), then the title.
    private var header: some View {
        HStack(spacing: 10) {
            if let onBack {
                Button {
                    // A typed number is saved when its field stops editing, so stop first.
                    NSApp.keyWindow?.makeFirstResponder(nil)
                    onBack()
                } label: { BackLabel() }
                .glassIconButtonStyle()
                .controlSize(.large)
                .keyboardShortcut("[", modifiers: .command)
                .help("Back (Esc)")
            }
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .lineLimit(1)
                .truncationMode(.tail)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 14)
        .padding(.top, 6)
        .frame(height: Self.headerHeight)
    }
}

extension DetailPage where Trailing == EmptyView {
    init(title: String, onBack: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, onBack: onBack, trailing: { EmptyView() }, content: content)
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

/// Picks a tag, or none: a pill with the tag's colour, and a menu of the tags.
struct TagPickerRow: View {
    var title = "Tag"
    let tags: [Tag]
    @Binding var selection: UUID?

    var body: some View {
        let current = tags.first { $0.id == selection }
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            Menu {
                Picker("", selection: $selection) {
                    label(nil).tag(UUID?.none)
                    ForEach(tags) { t in label(t).tag(Optional(t.id)) }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } label: { ValuePill(text: current?.title ?? "No Tag", dot: .some(current?.color)) }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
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
