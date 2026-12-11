import SwiftUI

/// Under the timer, like Clock's recent timers: the presets, then the recent sessions, in the
/// session menu's order. A row does what picking it in that menu does: it starts when the timer
/// is idle, or switches the session in progress to it, which keeps its time.
struct PresetList: View {
    @ObservedObject var c: TimerController

    var body: some View {
        let pinned = c.pinnedPresets, recents = c.recentPresets
        if pinned.isEmpty && recents.isEmpty {
            Text("Presets and recent sessions appear here. To add one, open New\u{00A0}Session (⌘N) and turn on Save\u{00A0}as\u{00A0}Preset.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 48)
                .padding(.top, 8)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // "Manage" sits on the first section's header.
                    if !pinned.isEmpty { section("Presets", pinned, manage: true) }
                    if !recents.isEmpty { section("Recents", recents, manage: pinned.isEmpty) }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func section(_ title: String, _ presets: [Preset], manage: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title.uppercased())
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                if manage {
                    Button("Manage") { WindowManager.shared.showSettings(); SettingsNav.shared.open(.presets) }
                        .buttonStyle(.plain)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(Theme.accent)
                        .help("Edit, reorder and add presets in Settings")
                }
            }
            .padding(.horizontal, 12)
            SettingsSection {
                ForEach(presets) { PresetStartRow(c: c, preset: $0) }
            }
        }
    }
}

/// One preset or recent: tag colour, name, its tag (when the title is the name) and whether it's
/// in use, its session length, and a round button. The whole row is the button.
struct PresetStartRow: View {
    @ObservedObject var c: TimerController
    let preset: Preset

    var body: some View {
        let tag = c.tags.first { $0.id == preset.tagID }
        let inUse = c.setup.presetID == preset.id
        // With a session in progress the row switches it; the one already in use has nothing to do.
        let switching = c.session != nil
        let nothingToDo = inUse && switching
        let detail = [normalizedTitle(preset.title) != nil ? tag?.title : nil, inUse ? "In use" : nil].compactMap { $0 }
        Button { c.choosePreset(preset.id) } label: {
            HStack(spacing: 10) {
                TagDot(color: tag?.color, size: 12)
                VStack(alignment: .leading, spacing: 2) {
                    Text(preset.name(tags: c.tags)).font(.system(size: 13)).lineLimit(1).truncationMode(.tail)
                    if !detail.isEmpty {
                        Text(detail.joined(separator: " · ")).font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Text("\(preset.durations.focusMinutes) min").font(.system(size: 13)).foregroundStyle(.secondary)
                Image(systemName: switching ? "arrow.left.arrow.right" : "play.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(Theme.accent.opacity(0.14)))
                    .opacity(nothingToDo ? 0 : 1)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(c.isLocked)
        // The one in use stays at full strength: it's the current one, not a switched-off one.
        .allowsHitTesting(!nothingToDo)
        .opacity(c.isLocked ? 0.5 : 1)
        .help(c.isLocked ? "Commitment Mode is on"
              : nothingToDo ? "In use"
              : switching ? "Switch the \(c.phase.isBreak ? "break" : "session") in progress to this, keeping its time"
              : "Start")
    }
}
