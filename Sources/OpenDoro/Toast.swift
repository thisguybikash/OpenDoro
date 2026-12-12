import AppKit
import SwiftUI

/// The notice: a non-activating floating panel in the top-right corner, like a macOS banner. A
/// session or break ending shows the app's icon, what ended and, if they're on, a motivational
/// quote, as Flow does, with nothing to press. Notices about blocking show their own symbol and,
/// where there's something to do, a button. It needs no Notification Center permission.
@MainActor
enum Toast {
    /// `app` shows OpenDoro's icon (a session or break ended); the others a coloured symbol.
    enum Accent { case app, failure, warning
        var color: Color {
            switch self {
            case .app: return .primary
            case .failure: return .red
            case .warning: return .orange
            }
        }
        var icon: Icon {
            switch self {
            case .app: return .hourglass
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
    /// What the last notice said, for the live check.
    private(set) static var last: Content?
    private static var dismissWork: DispatchWorkItem?

    static func show(_ content: Content, sound: String?, sticky: Bool = false) {
        if let sound { NSSound(named: NSSound.Name(sound))?.play() }
        dismiss()
        last = content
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
        var place = NSPoint.zero
        if let screen = NSScreen.main {
            let f = screen.visibleFrame
            place = NSPoint(x: f.maxX - host.fittingSize.width - 16, y: f.maxY - host.fittingSize.height - 12)
        }
        // Like a macOS banner, it slides in a little from the screen's edge as it fades in.
        p.setFrameOrigin(NSPoint(x: place.x + slide, y: place.y))
        p.alphaValue = 0
        p.orderFrontRegardless()
        // (A window's frame animates; setting its origin alone would jump.)
        let final = NSRect(origin: place, size: p.frame.size)
        Motion.animate(0.38, {
            p.animator().alphaValue = 1
            p.animator().setFrame(final, display: true)
        })
        panel = p
        let work = DispatchWorkItem { MainActor.assumeIsolated { dismiss() } }
        dismissWork = work
        // Long enough to read a quote; a notice with a button waits a little longer, a sticky one longer still.
        let seconds: Double = sticky ? 45 : (!content.actions.isEmpty ? 8 : (content.message.isEmpty ? 4 : 6))
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    static func dismiss() {
        dismissWork?.cancel()
        dismissWork = nil
        guard let p = panel else { return }
        panel = nil
        let to = p.frame.offsetBy(dx: slide, dy: 0)
        Motion.animate(0.22, {
            p.animator().alphaValue = 0
            p.animator().setFrame(to, display: true)
        }, completion: { p.orderOut(nil) })
    }

    /// How far the notice slides toward the screen's edge as it comes and goes; none with Reduce Motion.
    private static var slide: CGFloat { Motion.reduceMotion ? 0 : 24 }
}

/// A borderless panel can't become key unless it says so; this one can, without activating the app.
private final class ToastPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private struct ToastView: View {
    let content: Toast.Content
    let close: () -> Void
    @StateObject private var hover = Local(false)

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: content.message.isEmpty ? .center : .top, spacing: 11) {
                if content.accent == .app {
                    AppIconView(tile: 34)
                } else {
                    IconView(content.accent.icon, size: 20, weight: 1.6)
                        .foregroundStyle(content.accent.color)
                        .frame(width: 34, height: 34)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(content.title).font(.system(size: 13, weight: .semibold))
                    if !content.message.isEmpty {
                        Text(content.message).font(.system(size: 13)).foregroundStyle(.secondary)
                            .lineLimit(4)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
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
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(width: 344)
        .toastBackground()
        // As on a macOS banner, the close button shows in the top-left corner while the pointer is over it.
        .overlay(alignment: .topLeading) {
            if hover.value {
                Button(action: close) {
                    IconView(.closeFill, size: 18)
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.secondary, .regularMaterial)
                }
                .buttonStyle(.plain)
                .offset(x: -6, y: -6)
                .help("Close")
                .accessibilityLabel("Close")
                .transition(.opacity)
            }
        }
        .onHover { h in withAnimation(Motion.easeOut(0.14)) { hover.value = h } }
        .padding(8)   // room for the close button outside the corner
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
