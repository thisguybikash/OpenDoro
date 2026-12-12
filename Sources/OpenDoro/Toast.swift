import AppKit
import SwiftUI

/// The notice: a floating card in the top-right corner, drawn like a macOS notification. A session
/// or break ending shows OpenDoro's icon, what ended and, if they're on, a motivational quote.
/// While the pointer is over it, a close button shows in its corner and an Open button on its
/// right (or the notice's own button, such as Open Settings); clicking the card opens OpenDoro too.
/// It needs no Notification Center permission, and never takes the keyboard from your work.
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

    /// The card's size, as a macOS notification's: 344 points wide.
    static let width: CGFloat = 344
    /// Room around the card for its shadow and for the close button that sits over its corner.
    static let margin: CGFloat = 10

    private(set) static var panel: NSPanel?
    /// What the last notice said, for the live check.
    private(set) static var last: Content?
    /// Whether the pointer is over the notice. Tracked by its view in AppKit, so it works while
    /// OpenDoro isn't the app in front, as is usual.
    static let hover = Local(false)
    private static var dismissWork: DispatchWorkItem?
    private static var stay: TimeInterval = 4

    static func show(_ content: Content, sound: String?, sticky: Bool = false) {
        if let sound { NSSound(named: NSSound.Name(sound))?.play() }
        dismiss()
        last = content
        hover.value = false
        let view = ToastView(content: content, hover: hover, open: { openApp() }, close: { dismiss() })
        // The notice never brings OpenDoro forward (that would pull you out of your work), so its
        // panel isn't focused when you click it. A click there must still press the button under
        // it, so its view takes the first click; and the panel only takes key focus if a control
        // needs it, so the app you're typing in keeps the keyboard.
        let host = ToastHostView(rootView: view)
        host.onHover = { pointer(inside: $0) }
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
        p.hasShadow = false   // the card draws its own soft shadow
        p.hidesOnDeactivate = false
        p.acceptsMouseMovedEvents = true
        p.contentView = host
        var place = NSPoint.zero
        if let screen = NSScreen.main {
            // Where macOS puts its own: 16 points from the right edge, 12 below the menu bar.
            let f = screen.visibleFrame
            place = NSPoint(x: f.maxX - host.fittingSize.width - 16 + margin,
                            y: f.maxY - host.fittingSize.height - 12 + margin)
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
        // Long enough to read a quote; a notice with a button waits a little longer, a sticky one longer still.
        stay = sticky ? 45 : (!content.actions.isEmpty ? 8 : (content.message.isEmpty ? 4 : 6))
        scheduleDismiss(after: stay)
    }

    /// The pointer came over the notice or left it. As a macOS notification does, it stays while
    /// you're reading it, and goes a moment after the pointer leaves.
    static func pointer(inside: Bool) {
        withAnimation(Motion.easeOut(0.16)) { hover.value = inside }
        if inside { dismissWork?.cancel() } else { scheduleDismiss(after: 2.5) }
    }

    /// Whether the notice is set to go away by itself.
    static var leavesBySelf: Bool { dismissWork.map { !$0.isCancelled } ?? false }

    private static func scheduleDismiss(after seconds: TimeInterval) {
        dismissWork?.cancel()
        let work = DispatchWorkItem { MainActor.assumeIsolated { dismiss() } }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Opens OpenDoro's window on the timer and puts the notice away.
    static func openApp() {
        dismiss()
        WindowManager.shared.showMainWindow()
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

/// The notice's view. It takes the first click (OpenDoro isn't in front), and follows the pointer
/// with a tracking area that's active whichever app is in front: SwiftUI's own hover tracking
/// can miss a window of an app in the background.
private final class ToastHostView: NSHostingView<ToastView> {
    var onHover: ((Bool) -> Void)?
    private var area: NSTrackingArea?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let area { removeTrackingArea(area) }
        let a = NSTrackingArea(rect: bounds.insetBy(dx: Toast.margin, dy: Toast.margin),
                               options: [.mouseEnteredAndExited, .activeAlways], owner: self, userInfo: nil)
        addTrackingArea(a)
        area = a
    }

    override func mouseEntered(with event: NSEvent) { super.mouseEntered(with: event); onHover?(true) }
    override func mouseExited(with event: NSEvent) { super.mouseExited(with: event); onHover?(false) }
}

/// Laid out as a macOS notification is: the app's icon, then the title in semibold and the message
/// below it, both in the text colour, and "now" at the top right. On hover, a close button over the
/// top-left corner and, in place of "now", Open (or the notice's own button).
private struct ToastView: View {
    let content: Toast.Content
    @ObservedObject var hover: Local<Bool>
    @ObservedObject private var preview = HoverPreview.shared
    let open: () -> Void
    let close: () -> Void

    private var lit: Bool { hover.value || HoverPreview.on }

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            if content.accent == .app {
                AppIconView(tile: 31)
            } else {
                IconView(content.accent.icon, size: 22, weight: 1.6)
                    .foregroundStyle(content.accent.color)
                    .frame(width: 31, height: 31)
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(content.title).font(.system(size: 14, weight: .semibold))
                if !content.message.isEmpty {
                    Text(content.message).font(.system(size: 14))
                        .lineLimit(3)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.leading, 13)
        .padding(.trailing, 14)
        .padding(.vertical, 12)
        .frame(width: Toast.width)
        .frame(minHeight: 58)
        .contentShape(Rectangle())
        // Clicking the card opens OpenDoro, as clicking a notification opens its app.
        .onTapGesture { open() }
        .notificationBackground()
        .overlay(alignment: .topLeading) {
            if lit {
                Button(action: close) {
                    Image(systemName: Icon.closeFill.symbol)
                        .font(.system(size: 18))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.primary, .regularMaterial)
                        .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .offset(x: -7, y: -7)
                .help("Close")
                .accessibilityLabel("Close")
                .transition(.opacity)
            }
        }
        .padding(Toast.margin)
        .tint(Theme.accent)
        // The panel never takes focus (it would pull you out of your work), so its buttons would
        // draw as in a background window. Draw them as active: they work with one click.
        .environment(\.controlActiveState, .key)
    }

    /// "now" at the top right; on hover, Open or the notice's own buttons, centred on the right.
    @ViewBuilder private var trailing: some View {
        ZStack(alignment: .trailing) {
            Text("now")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(maxHeight: .infinity, alignment: .top)
                .opacity(lit ? 0 : 1)
            HStack(spacing: 6) {
                if content.actions.isEmpty {
                    Button("Open", action: open).help("Open OpenDoro")
                } else {
                    ForEach(content.actions) { a in Button(a.title) { close(); a.run() } }
                }
            }
            .controlSize(.small)
            .notificationButtonStyle()
            .opacity(lit ? 1 : 0)
            .allowsHitTesting(lit)
        }
        .fixedSize(horizontal: true, vertical: false)
    }
}

private extension View {
    /// A Liquid Glass card on macOS 26, rounded as a notification is (19 points); frosted material
    /// before. A soft shadow lifts it off what's behind.
    @ViewBuilder func notificationBackground() -> some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        Group {
            if #available(macOS 26, *) {
                glassEffect(.regular, in: shape)
            } else {
                background(.regularMaterial, in: shape)
                    .overlay(shape.strokeBorder(.white.opacity(0.08)))
            }
        }
        .shadow(color: .black.opacity(0.16), radius: 6, y: 2)
    }

    /// The hover buttons: glass capsules on macOS 26, as a notification's are.
    @ViewBuilder func notificationButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass).buttonBorderShape(.capsule)
        } else {
            buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }
}
