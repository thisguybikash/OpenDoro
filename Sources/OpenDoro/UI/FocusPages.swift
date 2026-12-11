import AppKit
import SwiftUI

// MARK: - App & Web Blocker

struct BlockerPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav
    @StateObject private var tab: Local<String>
    @StateObject private var newEntry = Local("")

    init(c: TimerController, nav: SettingsNav, initialTab: String = "App") {
        self.c = c
        self.nav = nav
        _tab = StateObject(wrappedValue: Local(initialTab))
    }

    var body: some View {
        DetailPage(title: "App & Web Blocker", onBack: nav.back) {
            Picker("", selection: $tab.value) {
                Text("App").tag("App")
                Text("Web").tag("Web")
            }
            .pickerStyle(.segmented).labelsHidden()
            if tab.value == "App" { apps } else { web }
        }
    }

    private var apps: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsSection(footer: "Apps on the list are hidden whenever they come forward during a running session — not during a break or while the timer is stopped.") {
                ToggleRow(title: "Block Apps", icon: .apps, isOn: $c.settings.enableAppBlocking)
            }
            SettingsSection(title: "Block List") {
                ForEach(c.settings.blockedAppBundleIDs, id: \.self) { id in
                    HStack(spacing: 10) {
                        Image(nsImage: appIcon(id)).resizable().frame(width: 22, height: 22)
                        Text(appName(id)).font(.system(size: 13))
                        Spacer()
                        RemoveButton { c.settings.blockedAppBundleIDs.removeAll { $0 == id } }
                    }
                    .padding(.horizontal, 12).frame(minHeight: 40)
                }
                StandardRow(title: "Add Apps…", icon: .plus, chevron: false) { pickApps() }
            }
        }
    }

    private var web: some View {
        VStack(alignment: .leading, spacing: 20) {
            SettingsSection(footer: c.settings.webListType == .block
                            ? "URLs on the list are blocked during a session, not during a break or when the timer is stopped."
                            : "Only URLs on the list can be opened during a session.") {
                ToggleRow(title: "Block Websites", icon: .globe, isOn: $c.settings.enableWebBlocking)
                SelectionRow(title: "List Type", icon: .list, selection: $c.settings.webListType,
                             options: WebListType.allCases) { $0.title }
            }
            SettingsSection(title: c.settings.webListType == .block ? "Block List" : "Allow List",
                            footer: "Keywords match anywhere in a URL: “facebook” blocks every URL containing it, no www or https needed. Prefix with * to match one exact address: *https://www.facebook.com blocks that site but not business.facebook.com.") {
                ForEach(c.settings.webEntries, id: \.self) { e in
                    HStack {
                        Text(e).font(.system(size: 13))
                        Spacer()
                        RemoveButton { c.settings.webEntries.removeAll { $0 == e } }
                    }
                    .padding(.horizontal, 12).frame(minHeight: 36)
                }
                HStack {
                    TextFieldRow(placeholder: "Enter website name", text: $newEntry.value, onSubmit: addEntry)
                    Button("Add", action: addEntry)
                        .glassButtonStyle()
                        .controlSize(.small)
                        .disabled(newEntry.value.trimmingCharacters(in: .whitespaces).isEmpty).padding(.trailing, 10)
                }
            }
            SettingsSection(title: "Browsers",
                            footer: "The first time a browser is checked, macOS asks whether OpenDoro may control it. Browsers that aren't open are never launched.") {
                ForEach(Browser.all) { b in
                    ToggleRow(title: b.name, isOn: Binding(
                        get: { c.settings.webBrowsers.contains(b.bundleID) },
                        set: { on in
                            if on { c.settings.webBrowsers.append(b.bundleID) } else { c.settings.webBrowsers.removeAll { $0 == b.bundleID } }
                        }))
                }
            }
        }
    }

    private func addEntry() {
        let v = newEntry.value.trimmingCharacters(in: .whitespaces)
        guard !v.isEmpty, !c.settings.webEntries.contains(v) else { return }
        c.settings.webEntries.append(v)
        newEntry.value = ""
    }

    private func appName(_ id: String) -> String {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return id }
        return FileManager.default.displayName(atPath: url.path).replacingOccurrences(of: ".app", with: "")
    }

    private func appIcon(_ id: String) -> NSImage {
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else {
            return Icon.appWindow.image(size: 20)
        }
        return NSWorkspace.shared.icon(forFile: url.path)
    }

    private func pickApps() {
        let p = NSOpenPanel()
        p.allowedContentTypes = [.application]
        p.directoryURL = URL(fileURLWithPath: "/Applications")
        p.allowsMultipleSelection = true
        p.prompt = "Block"
        guard p.runModal() == .OK else { return }
        for url in p.urls {
            if let id = Bundle(url: url)?.bundleIdentifier, !c.settings.blockedAppBundleIDs.contains(id) {
                c.settings.blockedAppBundleIDs.append(id)
            }
        }
    }
}

// MARK: - Tags

struct TagsPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Manage Tags", onBack: nav.back) {
            SettingsSection(footer: "Organize sessions with tags. Statistics can show your time by tag.") {
                if c.tags.isEmpty {
                    Text("No Tags").foregroundStyle(.secondary).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                }
                ForEach(Array(c.tags.enumerated()), id: \.element.id) { i, t in
                    HStack(spacing: 10) {
                        Circle().fill(t.color).frame(width: 12, height: 12)
                        Text(t.title).font(.system(size: 13))
                        Spacer()
                        RowIconButton(icon: .chevronUp, help: "Move Up") { move(i, -1) }.disabled(i == 0)
                        RowIconButton(icon: .chevronDown, help: "Move Down") { move(i, 1) }.disabled(i == c.tags.count - 1)
                        Button { nav.push(.tagEdit(t.id)) } label: { IconView(.chevronRight, size: 14) }.buttonStyle(.plain).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 12).frame(minHeight: 40)
                    .contentShape(Rectangle())
                    .onTapGesture { nav.push(.tagEdit(t.id)) }
                }
                StandardRow(title: "Add Tag", icon: .plus, chevron: false) {
                    let t = Tag(title: "New Tag", colorHex: Tag.palette[c.tags.count % Tag.palette.count])
                    c.tags.append(t)
                    nav.push(.tagEdit(t.id))
                }
            }
        }
    }

    private func move(_ i: Int, _ d: Int) {
        let j = i + d
        guard c.tags.indices.contains(j) else { return }
        c.tags.swapAt(i, j)
    }
}

struct TagEditPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav
    let tagID: UUID
    @StateObject private var confirmDelete = Local(false)

    private var index: Int? { c.tags.firstIndex { $0.id == tagID } }

    var body: some View {
        DetailPage(title: "Tag", onBack: nav.back) {
            if let i = index {
                SettingsSection {
                    TextFieldWithTitleRow(title: "Title", placeholder: "Tag name", text: $c.tags[i].title)
                    HStack(spacing: 8) {
                        Text("Color").font(.system(size: 13))
                        Spacer()
                        ForEach(Tag.palette, id: \.self) { hex in
                            Circle().fill(Color(hex: hex)).frame(width: 18, height: 18)
                                .overlay(Circle().strokeBorder(Color.primary.opacity(c.tags[i].colorHex == hex ? 0.8 : 0), lineWidth: 2).padding(-3))
                                .onTapGesture { c.tags[i].colorHex = hex }
                        }
                    }
                    .padding(.horizontal, 12).frame(minHeight: 40)
                }
                SettingsSection {
                    StandardRow(title: "Delete Tag", chevron: false, role: .destructive) { confirmDelete.value = true }
                }
                .alert("Delete tag “\(c.tags[i].title)”?", isPresented: $confirmDelete.value) {
                    Button("Delete", role: .destructive) { c.deleteTag(tagID); nav.back() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    let n = c.records.filter { $0.tagID == tagID }.count
                    let m = c.pinnedPresets.filter { $0.tagID == tagID }.count
                    let users = [n > 0 ? "\(n) session\(n == 1 ? "" : "s")" : nil, m > 0 ? "\(m) preset\(m == 1 ? "" : "s")" : nil]
                        .compactMap { $0 }.joined(separator: " and ")
                    Text(users.isEmpty ? "This can't be undone." : "This tag is used by \(users), which will lose it. This can't be undone.")
                }
            } else {
                Text("This tag no longer exists.").foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Presets

/// Presets in the order the session menu lists them, then the recents.
struct PresetsPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Presets", onBack: nav.back) {
            let pinned = c.pinnedPresets
            SettingsSection(footer: "Presets appear in this order under the timer and in the session menu, which opens from the tag.") {
                if pinned.isEmpty {
                    Text("No Presets").foregroundStyle(.secondary).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                }
                ForEach(Array(pinned.enumerated()), id: \.element.id) { i, p in
                    PresetRow(c: c, preset: p, open: { nav.push(.presetEdit(p.id)) }) {
                        RowIconButton(icon: .chevronUp, help: "Move Up") { c.movePreset(p.id, by: -1) }.disabled(i == 0)
                        RowIconButton(icon: .chevronDown, help: "Move Down") { c.movePreset(p.id, by: 1) }.disabled(i == pinned.count - 1)
                    }
                }
                StandardRow(title: "Add Preset", icon: .plus, chevron: false) { nav.push(.presetEdit(c.addPreset())) }
            }
            let recents = c.recentPresets
            SettingsSection(title: "Recents",
                            footer: "Sessions you started with a title or custom durations. Only the last \(Preset.maxRecents) are kept; pin one to keep it as a preset.") {
                if recents.isEmpty {
                    Text("No Recent Sessions").foregroundStyle(.secondary).padding(.horizontal, 12)
                        .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                }
                ForEach(recents) { p in
                    PresetRow(c: c, preset: p, open: { nav.push(.presetEdit(p.id)) }) {
                        RowIconButton(icon: .pin, help: "Save as Preset") { c.pinPreset(p.id) }
                    }
                }
            }
        }
    }
}

/// One preset or recent: tag colour, name, tag and whether it's in use, its session length.
struct PresetRow<Accessories: View>: View {
    @ObservedObject var c: TimerController
    let preset: Preset
    let open: () -> Void
    @ViewBuilder var accessories: Accessories

    var body: some View {
        let tag = c.tags.first { $0.id == preset.tagID }
        let inUse = c.setup.presetID == preset.id
        // The tag only needs naming when the title is the name.
        let detail = [normalizedTitle(preset.title) != nil ? tag?.title : nil, inUse ? "In use" : nil].compactMap { $0 }
        HStack(spacing: 10) {
            TagDot(color: tag?.color, size: 12)
            VStack(alignment: .leading, spacing: 2) {
                Text(preset.name(tags: c.tags)).font(.system(size: 13)).lineLimit(1)
                if !detail.isEmpty {
                    Text(detail.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            Spacer()
            Text("\(preset.durations.focusMinutes) min").font(.system(size: 13)).foregroundStyle(.secondary)
            accessories
            Button(action: open) { IconView(.chevronRight, size: 14) }.buttonStyle(.plain).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
        .frame(minHeight: 40)
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }
}

/// Edits a preset or recent in place. If the timer is using it, changes apply right away.
struct PresetEditPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav
    let presetID: UUID
    @StateObject private var confirmDelete = Local(false)

    var body: some View {
        let found = c.presets.preset(presetID)
        DetailPage(title: found?.pinned == false ? "Recent Session" : "Preset", onBack: nav.back) {
            if let p = found {
                let kind = p.pinned ? "preset" : "recent session"
                let inUse = c.setup.presetID == p.id
                let b = Binding(get: { c.presets.preset(presetID) ?? p }, set: { c.updatePreset($0) })
                SettingsSection(footer: "Without a title, it's named after its tag.") {
                    TextFieldWithTitleRow(title: "Title", placeholder: "Optional", text: Binding(
                        get: { b.wrappedValue.title ?? "" },
                        set: { b.wrappedValue.title = $0.isEmpty ? nil : $0 }))
                    TagPickerRow(tags: c.tags, selection: b.tagID)
                }
                SettingsSection(title: "Durations", footer: inUse ? "The timer is using this \(kind), so changes apply right away." : nil) {
                    DurationRows(durations: b.durations)
                }
                if !p.pinned {
                    SettingsSection(footer: "Presets stay until you delete them. Recents keep only the last \(Preset.maxRecents) sessions.") {
                        StandardRow(title: "Save as Preset", icon: .pin, chevron: false) { c.pinPreset(presetID) }
                    }
                }
                SettingsSection {
                    StandardRow(title: p.pinned ? "Delete Preset" : "Remove from Recents", chevron: false, role: .destructive) {
                        confirmDelete.value = true
                    }
                }
                .alert(p.pinned ? "Delete preset “\(p.name(tags: c.tags))”?" : "Remove “\(p.name(tags: c.tags))” from Recents?",
                       isPresented: $confirmDelete.value) {
                    Button(p.pinned ? "Delete" : "Remove", role: .destructive) { c.deletePreset(presetID); nav.back() }
                    Button("Cancel", role: .cancel) {}
                } message: {
                    Text((inUse ? "The timer is using it and goes back to your default durations. " : "")
                         + "Sessions you've recorded don't change.")
                }
            } else {
                Text("This preset no longer exists.").foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Keyboard shortcuts

struct ShortcutsPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var nav: SettingsNav

    var body: some View {
        DetailPage(title: "Keyboard Shortcuts", onBack: nav.back) {
            SettingsSection(title: "Local Shortcuts", footer: "Local shortcuts work while an OpenDoro window is in front.") {
                keyRow("Start or stop timer", "Space")
                keyRow("Go back, or close window", "Esc")
                keyRow("New session", "⌘ N")
                keyRow("Timer, Statistics, Settings", "⌘ 1–3")
                keyRow("Open settings", "⌘ ,")
                keyRow("Close window", "⌘ W")
            }
            SettingsSection(title: "Global Shortcuts", footer: "Global shortcuts work no matter which app is in front. Click a shortcut, then press the new key combination (it must include ⌘, ⌥ or ⌃).") {
                ToggleRow(title: "Enable Global Hotkeys", icon: .command, isOn: $c.settings.enableGlobalHotkeys)
                ForEach(HotkeyAction.allCases) { a in
                    HStack {
                        Text(a.title).font(.system(size: 13))
                        Spacer()
                        ShortcutRecorder(combo: Binding(
                            get: { c.settings.hotkeys[a] ?? a.defaultCombo },
                            set: { c.settings.hotkeys[a] = $0 }))
                    }
                    .padding(.horizontal, 12).frame(minHeight: 40)
                    .opacity(c.settings.enableGlobalHotkeys ? 1 : 0.5)
                }
            }
        }
    }

    private func keyRow(_ title: String, _ key: String) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            KeyCap(text: key)
        }
        .padding(.horizontal, 12).frame(minHeight: 40)
    }
}

struct KeyCap: View {
    let text: String
    var highlighted = false
    var body: some View {
        Text(text).font(.system(size: 12, weight: .medium, design: .rounded))
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(RoundedRectangle(cornerRadius: 5).fill(highlighted ? Theme.accent.opacity(0.18) : Color.primary.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(highlighted ? Theme.accent : Color.primary.opacity(0.12)))
    }
}

@MainActor
final class RecorderModel: ObservableObject {
    @Published var recording = false
    private var monitor: Any?
    func start(_ done: @escaping (KeyCombo) -> Void) {
        stop()
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] e in
            if e.keyCode == 53 { self?.stop(); return nil } // Esc cancels
            if let combo = KeyCombo(event: e) { done(combo); self?.stop(); return nil }
            NSSound.beep()
            return nil
        }
    }
    func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        recording = false
    }
}

struct ShortcutRecorder: View {
    @Binding var combo: KeyCombo
    @StateObject private var model = RecorderModel()
    var body: some View {
        Button { model.recording ? model.stop() : model.start { combo = $0 } } label: { label }
            .recorderButtonStyle(recording: model.recording)
            .onDisappear { model.stop() }
    }

    /// On macOS 26 the button is a glass capsule (filled while recording); before, a key cap.
    @ViewBuilder private var label: some View {
        let text = model.recording ? "Type shortcut…" : combo.display
        if #available(macOS 26, *) {
            Text(text).font(.system(size: 12, weight: .medium, design: .rounded)).monospacedDigit()
        } else {
            KeyCap(text: text, highlighted: model.recording)
        }
    }
}

private extension View {
    @ViewBuilder func recorderButtonStyle(recording: Bool) -> some View {
        if #available(macOS 26, *) {
            glassButtonStyle(prominent: recording).buttonBorderShape(.capsule).controlSize(.small)
        } else {
            buttonStyle(.plain)
        }
    }
}

/// Removes an entry from a list: a red minus in a small glass circle on macOS 26, a red
/// minus circle before.
struct RemoveButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            if #available(macOS 26, *) {
                IconView(.minus, size: 12, weight: 1.8).foregroundStyle(.red)
            } else {
                IconView(.minus, size: 14, weight: 1.8).foregroundStyle(.red)
            }
        }
        .glassIconButtonStyle()
        .controlSize(.small)
        .help("Remove")
        .accessibilityLabel("Remove")
    }
}

/// A small action inside a row (move up or down, pin): a glass circle on macOS 26, a plain icon before.
struct RowIconButton: View {
    let icon: Icon
    let help: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            IconView(icon, size: 14, weight: 1.6)
        }
        .glassIconButtonStyle()
        .foregroundStyle(.secondary)
        .help(help)
        .accessibilityLabel(help)
    }
}
