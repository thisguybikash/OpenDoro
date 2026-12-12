import AppKit
import SwiftUI

/// OpenDoro's motion, in one place: a strong ease-out for things that appear, move or resize in
/// response to you, a gentle ease-in-out for colour that changes on its own (a break beginning),
/// and short durations. With Reduce Motion on (System Settings → Accessibility → Display), nothing
/// slides or resizes over time; fades stay, as they help you see what changed.
@MainActor
enum Motion {
    /// Starts fast and settles: things that respond to you. (cubic-bezier 0.23, 1, 0.32, 1)
    static let easeOutPoints: (Float, Float, Float, Float) = (0.23, 1, 0.32, 1)
    /// Even on both ends: colour and state that change by themselves. (0.45, 0, 0.55, 1)
    static let easeInOutPoints: (Float, Float, Float, Float) = (0.45, 0, 0.55, 1)

    static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    // MARK: SwiftUI

    static func easeOut(_ duration: Double) -> Animation {
        let p = easeOutPoints
        return .timingCurve(Double(p.0), Double(p.1), Double(p.2), Double(p.3), duration: duration)
    }

    static func easeInOut(_ duration: Double) -> Animation {
        let p = easeInOutPoints
        return .timingCurve(Double(p.0), Double(p.1), Double(p.2), Double(p.3), duration: duration)
    }

    /// A page of the window replacing another: a short fade with a small slide from the side it
    /// comes from, or a plain fade with Reduce Motion on.
    static let page = easeOut(0.24)
    /// The timer's state: Play and Pause, the dimmed digits while paused.
    static let state = easeOut(0.18)
    /// The window's colour and the cycle as a session or break begins.
    static let phase = easeInOut(0.35)
    /// The Statistics bars as you step through weeks or change what they count.
    static let chart = easeOut(0.32)
    /// A button sinking while it's pressed.
    static let press = easeOut(0.16)

    // MARK: AppKit

    static func timing(_ points: (Float, Float, Float, Float)) -> CAMediaTimingFunction {
        CAMediaTimingFunction(controlPoints: points.0, points.1, points.2, points.3)
    }

    /// Runs `changes` on windows' animators with the given curve, or at once when `duration` is 0.
    static func animate(_ duration: TimeInterval, curve points: (Float, Float, Float, Float) = easeOutPoints,
                        _ changes: @escaping () -> Void, completion: (() -> Void)? = nil) {
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = duration
            ctx.timingFunction = timing(points)
            ctx.allowsImplicitAnimation = true
            changes()
        }, completionHandler: completion)
    }
}

/// A page coming in or going out. One that's leaving no longer counts toward the window's height,
/// so the window starts fitting the new page at once rather than after the old one has faded.
struct PageSlide: ViewModifier {
    let offset: CGFloat
    let opacity: Double
    var leaving = false
    func body(content: Content) -> some View {
        content.offset(x: offset).opacity(opacity)
            .transformPreference(PageHeightKey.self) { if leaving { $0 = 0 } }
            .allowsHitTesting(!leaving)
    }
}

extension AnyTransition {
    /// A page replacing another: the new one fades in, sliding 16 points from the side it belongs
    /// to (from the right going forward, from the left going back); the old one fades out where
    /// it is, so the two never slide across each other. Reduce Motion: fades only.
    @MainActor static func page(forward: Bool) -> AnyTransition {
        let d: CGFloat = Motion.reduceMotion ? 0 : 16
        return .asymmetric(
            insertion: .modifier(active: PageSlide(offset: forward ? d : -d, opacity: 0), identity: PageSlide(offset: 0, opacity: 1)),
            removal: .modifier(active: PageSlide(offset: 0, opacity: 0, leaving: true), identity: PageSlide(offset: 0, opacity: 1)))
    }
}
