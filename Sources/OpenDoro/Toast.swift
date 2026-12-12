import AppKit
import SwiftUI

/// Custom toast panel (pattern from Raycast's FocusNotificationToastPanel): a non-activating
/// floating panel in the top-right corner with an accent, message and action buttons.
/// It needs no Notification Center permission.
@MainActor
enum Toast {
    enum Accent { case success, failure, warning
        var color: Color {
            switch self {
            case .success: return .green   // success stays green, the colour people read as "done"
            case .failure: return .red
            case .warning: return .orange
            }
        }
        var icon: Icon {
            switch self {
            case .success: return .success
            case .failure: return .shield
            case .warning: return .alert
            }
        }
    }

    struct Action: Identifiable {
        let id = UUID()
        let title: String
        let run: @MainActor () -> Void
    }

    struct Content {
        var title: String
        var message: String
        var accent: Accent
        var actions: [Action]
    }

    private(set) static var panel: NSPanel?
    private static var dismissWork: DispatchWorkItem?

    static func show(_ content: Content, sound: String?, sticky: Bool = false) {
        if let sound { NSSound(named: NSSound.Name(sound))?.play() }
        dismiss()
        let view = ToastView(content: content, close: { dismiss() })
        // The notice never brings OpenDoro forward (that would pull you out of your work), so its
        // panel isn't focused when you click it. A click there must still press the button under
        // it, so its view takes the first click; and the panel only takes key focus if a control
        // needs it, so the app you're typing in keeps the keyboard.
        let host = FirstClickHostingView(rootView: view)
        host.frame.size = host.fittingSize
        let p = ToastPanel(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                           styleMask: [.nonactivatingPanel, .borderless], backing: .buffered, defer: false)
        p.becomesKeyOnlyIfNeeded = true
        p.isFloatingPanel = true
        // Above the full-screen break (and the screen glow), which would otherwise cover it.
        p.level = NSWindow.Level(rawValue: NSWindow.Level.screenSaver.rawValue + 1)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        p.backgroundColor = .clear
        p.isOpaque = false
        p.hasShadow = true
        p.hidesOnDeactivate = false
        p.contentView = host
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            p.setFrameOrigin(NSPoint(x: f.maxX - host.fittingSize.width - 16, y: f.maxY - host.fittingSize.height - 12))
        }
        p.alphaValue = 0
        p.orderFrontRegardless()
        NSAnimationContext.runAnimationGroup { $0.duration = 0.18; p.animator().alphaValue = 1 }
        panel = p
        let work = DispatchWorkItem { MainActor.assumeIsolated { dismiss() } }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + (sticky ? 45 : (content.actions.isEmpty ? 4 : 8)), execute: work)
    }

    static func dismiss() {
        dismissWork?.cancel()
        dismissWork = nil
        guard let p = panel else { return }
        panel = nil
        NSAnimationContext.runAnimationGroup({ $0.duration = 0.15; p.animator().alphaValue = 0 },
                                            completionHandler: { p.orderOut(nil) })
    }
}

/// A borderless panel can't become key unless it says so; this one can, without activating the app.
private final class ToastPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private struct ToastView: View {
    let content: Toast.Content
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                IconView(content.accent.icon, size: 20, weight: 1.6)
                    .foregroundStyle(content.accent.color)
                VStack(alignment: .leading, spacing: 2) {
                    Text(content.title).font(.system(size: 13, weight: .semibold))
                    Text(content.message).font(.system(size: 12)).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(action: close) {
                    IconView(.close, size: 11, weight: 1.6).foregroundStyle(.secondary)
                }
                .glassIconButtonStyle()
                .controlSize(.mini)
                .help("Close")
                .accessibilityLabel("Close")
            }
            if !content.actions.isEmpty {
                HStack(spacing: 8) {
                    Spacer()
                    // The last action is the main one, filled with the accent, as in a system alert.
                    ForEach(content.actions) { a in
                        Button(a.title) { close(); a.run() }
                            .controlSize(.small)
                            .glassButtonStyle(prominent: a.id == content.actions.last?.id)
                    }
                }
            }
        }
        .padding(14)
        .frame(width: 320)
        .toastBackground()
        .tint(Theme.accent)
        // The panel never takes focus (it would pull you out of your work), so its buttons would
        // draw as in a background window. Draw them as active: they work with one click.
        .environment(\.controlActiveState, .key)
    }
}

private extension View {
    /// A floating glass panel on macOS 26, like a system notification; frosted material before.
    @ViewBuilder func toastBackground() -> some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        if #available(macOS 26, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(.white.opacity(0.08)))
        }
    }
}
