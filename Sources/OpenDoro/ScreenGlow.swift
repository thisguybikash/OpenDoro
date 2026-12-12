import AppKit
import SwiftUI

/// A soft glow around the edges of every screen when a session completes (the same idea
/// as Raycast Focus's glow overlay). The windows ignore the mouse and never take focus.
@MainActor
enum ScreenGlow {
    private static var windows: [NSWindow] = []
    private static var hideWork: DispatchWorkItem?

    static func flash(color: NSColor, duration: TimeInterval = 2.6) {
        hideWork?.cancel()
        windows.forEach { $0.orderOut(nil) }
        windows = NSScreen.screens.map { screen in
            let w = NSWindow(contentRect: screen.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            w.setFrame(screen.frame, display: false)
            w.isOpaque = false
            w.backgroundColor = .clear
            w.hasShadow = false
            w.ignoresMouseEvents = true
            w.level = .screenSaver
            w.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
            w.isReleasedWhenClosed = false
            w.contentView = NSHostingView(rootView: GlowView(color: Color(nsColor: color)))
            w.alphaValue = 0
            w.orderFrontRegardless()
            Motion.animate(0.45, { w.animator().alphaValue = 1 })
            return w
        }
        let work = DispatchWorkItem { MainActor.assumeIsolated { fadeOut() } }
        hideWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + duration, execute: work)
    }

    static func fadeOut() {
        let ws = windows
        windows.removeAll()
        for w in ws {
            Motion.animate(0.9, curve: Motion.easeInOutPoints, { w.animator().alphaValue = 0 }, completion: { w.orderOut(nil) })
        }
    }
}

struct GlowView: View {
    let color: Color
    @StateObject private var pulse = Local(false)

    var body: some View {
        GeometryReader { g in
            let t = min(90, min(g.size.width, g.size.height) * 0.12)
            let stops: [Gradient.Stop] = [.init(color: color.opacity(0.9), location: 0),
                                          .init(color: color.opacity(0.45), location: 0.25),
                                          .init(color: color.opacity(0), location: 1)]
            ZStack {
                VStack(spacing: 0) {
                    LinearGradient(stops: stops, startPoint: .top, endPoint: .bottom).frame(height: t)
                    Spacer(minLength: 0)
                    LinearGradient(stops: stops, startPoint: .bottom, endPoint: .top).frame(height: t)
                }
                HStack(spacing: 0) {
                    LinearGradient(stops: stops, startPoint: .leading, endPoint: .trailing).frame(width: t)
                    Spacer(minLength: 0)
                    LinearGradient(stops: stops, startPoint: .trailing, endPoint: .leading).frame(width: t)
                }
                Rectangle().strokeBorder(color, lineWidth: 3)
            }
        }
        .opacity(pulse.value ? 1 : 0.65)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .onAppear {
            // A gentle breathing while it shows; with Reduce Motion on it holds still and just fades.
            if Motion.reduceMotion { pulse.value = true; return }
            withAnimation(Motion.easeInOut(0.8).repeatForever(autoreverses: true)) { pulse.value = true }
        }
    }
}
