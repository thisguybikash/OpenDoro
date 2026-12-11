import AppKit
import SwiftUI

/// What the New Session page is filling in.
@MainActor
final class NewSessionDraft: ObservableObject {
    @Published var title = ""
    @Published var tagID: UUID?
    @Published var durations: DurationConfig
    @Published var saveAsPreset = false

    /// Starts from the tag and durations in use.
    init(c: TimerController) {
        tagID = c.setup.tagID
        durations = c.durations
    }
}

/// New Session, like a new timer in Clock: an optional title, a tag and its own
/// durations. Sessions with a title or custom durations are remembered in Recents;
/// "Save as Preset" keeps one under Presets.
struct NewSessionPage: View {
    /// Shown as a sheet over the main window.
    static let sheetWidth: CGFloat = 400
    static let idealHeight: CGFloat = 600

    @ObservedObject var c: TimerController
    let onDone: () -> Void
    @StateObject private var d: NewSessionDraft
    @FocusState private var titleFocused: Bool

    init(c: TimerController, onDone: @escaping () -> Void) {
        self.c = c
        self.onDone = onDone
        _d = StateObject(wrappedValue: NewSessionDraft(c: c))
    }

    var body: some View {
        VStack(spacing: 0) {
            // A sheet: Cancel (Esc) and Start (Return) are at the bottom.
            Text("New Session").font(.system(size: 13, weight: .semibold)).frame(height: 40)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    SettingsSection {
                        TextField("Title (optional)", text: $d.title)
                            .textFieldStyle(.plain)
                            .font(.system(size: 13))
                            .focused($titleFocused)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                        TagPickerRow(tags: c.tags, selection: $d.tagID)
                    }
                    SettingsSection(title: "Durations") {
                        DurationRows(durations: $d.durations)
                    }
                    SettingsSection {
                        ToggleRow(title: "Save as Preset", description: "Keep it under Presets in the session menu.",
                                  isOn: $d.saveAsPreset)
                    }
                }
                .padding(16)
            }
            Divider()
            VStack(alignment: .leading, spacing: 10) {
                if let note {
                    Text(note)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack {
                    Spacer()
                    Button("Cancel", action: onDone).keyboardShortcut(.cancelAction)
                    Button("Start", action: start).keyboardShortcut(.defaultAction).disabled(c.isLocked)
                }
            }
            .padding(12)
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .onAppear { titleFocused = true }
    }

    private var note: String? {
        if c.isLocked { return "Commitment Mode is on, so the session in progress can't be replaced." }
        if c.session != nil {
            return "Starting ends the \(c.phase.isBreak ? "break" : "session") in progress, which is saved as incomplete."
        }
        return nil
    }

    private func start() {
        // A typed number is saved when its field stops editing, so stop editing first
        // and start on the next turn of the run loop.
        NSApp.keyWindow?.makeFirstResponder(nil)
        DispatchQueue.main.async {
            MainActor.assumeIsolated {
                guard c.startNew(title: d.title, tagID: d.tagID, durations: d.durations, saveAsPreset: d.saveAsPreset) else { return }
                onDone()
            }
        }
    }
}
