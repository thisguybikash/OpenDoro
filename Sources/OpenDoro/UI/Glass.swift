import SwiftUI

// Liquid Glass, from macOS 26. Each modifier here draws the glass version on macOS 26 and
// later, and the app's earlier look on macOS 14 and 15, so views use one name for both.
//
// As in Apple's own apps, glass is the control and navigation layer: the toolbar, buttons,
// sliders, switches, bars and floating panels. Content (grouped rows, stat tiles, the chart)
// stays on solid surfaces underneath, so the glass has something to sit on.

enum GlassMetrics {
    /// Grouped cards are rounder on macOS 26, in step with its rounder windows and controls.
    static var cardRadius: CGFloat {
        if #available(macOS 26, *) { return 14 } else { return 10 }
    }
}

extension View {
    /// A grouped content card (settings sections, stat tiles, the streak card). On macOS 26 it's a
    /// quiet grey fill, like the groups in System Settings, which lets the glass controls inside
    /// stand out; before, a raised surface with a hairline. A tint fills it with that colour.
    @ViewBuilder func cardSurface(cornerRadius: CGFloat = GlassMetrics.cardRadius, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26, *) {
            background(shape.fill(tint?.opacity(0.14) ?? Color(nsColor: .quaternarySystemFill)))
        } else {
            background(shape.fill(tint?.opacity(0.12) ?? Color(nsColor: .controlBackgroundColor)))
                .overlay(shape.strokeBorder(Color.primary.opacity(tint == nil ? 0.06 : 0)))
        }
    }

    /// A custom button face that is itself a control (the active-preset banner): interactive glass
    /// in a rounded rectangle on macOS 26, tinted; a tinted card before.
    @ViewBuilder func glassPanelButtonFace(tint: Color, cornerRadius: CGFloat = GlassMetrics.cardRadius) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(tint.opacity(0.25)).interactive(), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            cardSurface(cornerRadius: cornerRadius, tint: tint)
        }
    }


    /// A glass capsule behind a custom control label (the session chip). Before macOS 26, a fill.
    @ViewBuilder func glassCapsule(tint: Color?, fallbackFill: Color, interactive: Bool = true) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(tint?.opacity(0.35)).interactive(interactive), in: Capsule())
        } else {
            background(Capsule().fill(fallbackFill))
        }
    }

    /// A glass circle behind an icon (the preset rows' play button). Before macOS 26, a fill.
    @ViewBuilder func glassCircle(tint: Color? = nil, fallbackFill: Color) -> some View {
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(tint?.opacity(0.35)), in: Circle())
        } else {
            background(Circle().fill(fallbackFill))
        }
    }

    /// A glass button, or a bordered one before macOS 26. Prominent is filled with the tint;
    /// the plain one is clear glass whatever the tint around it, so only the main action is coloured.
    @ViewBuilder func glassButtonStyle(prominent: Bool = false) -> some View {
        if #available(macOS 26, *) {
            if prominent { buttonStyle(.glassProminent) } else { buttonStyle(.glass).tint(nil) }
        } else {
            if prominent { buttonStyle(.borderedProminent) } else { buttonStyle(.bordered) }
        }
    }

    /// A round glass button for a lone icon (Back, previous and next, remove, reorder). Before
    /// macOS 26 the icon stays a plain, borderless button.
    @ViewBuilder func glassIconButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass).buttonBorderShape(.circle).tint(nil)
        } else {
            buttonStyle(.plain)
        }
    }

    /// A small glass capsule for a text link beside a heading ("Manage", "Today"), its text in the
    /// accent colour. Before macOS 26, accent-coloured text.
    @ViewBuilder func glassLinkButtonStyle() -> some View {
        if #available(macOS 26, *) {
            buttonStyle(.glass).buttonBorderShape(.capsule).controlSize(.small).tint(nil).foregroundStyle(Theme.accentText)
        } else {
            buttonStyle(.plain).foregroundStyle(Theme.accentText)
        }
    }

    /// Clear glass, for buttons over a picture or a colour (the full-screen break). Before
    /// macOS 26, the system's default button.
    @ViewBuilder func clearGlassButtonStyle() -> some View {
        if #available(macOS 26, *) { buttonStyle(.glass(.clear)) } else { self }
    }

    /// A bar along the top or bottom of a page (a title, Back, Cancel and Start). From macOS 26
    /// the content scrolls under it, softened by the scroll edge effect, so it needs no divider.
    /// Before, it's stacked above or below the content with a divider between.
    @ViewBuilder func glassBar<Bar: View>(_ edge: VerticalEdge, @ViewBuilder _ bar: () -> Bar) -> some View {
        if #available(macOS 26, *) {
            safeAreaBar(edge: edge, content: bar)
                .scrollEdgeEffectStyle(.soft, for: edge == .top ? .top : .bottom)
        } else {
            VStack(spacing: 0) {
                if edge == .bottom { self; Divider() }
                bar()
                if edge == .top { Divider(); self }
            }
        }
    }
}

// MARK: - Hover and press

/// A borderless button that answers the pointer as macOS's own toolbar and sidebar buttons do: a
/// soft tint appears behind it while the pointer is over it, a little deeper while it's pressed,
/// and none when it's disabled. The tint is the text colour at low opacity, so it suits light and
/// dark glass alike. Use it for icon buttons, rows and chips that have no bezel of their own.
struct HoverButtonStyle: ButtonStyle {
    enum Shape { case circle, capsule, rounded(CGFloat) }
    var shape: Shape = .circle
    /// How far the tint sits inside the button's frame.
    var inset: CGFloat = 0
    /// Rows take a fainter tint than icon buttons, as list rows do in macOS.
    var strength: Double = 1

    func makeBody(configuration: Configuration) -> some View {
        HoverButtonBody(configuration: configuration, shape: shape, inset: inset, strength: strength)
    }
}

private struct HoverButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let shape: HoverButtonStyle.Shape
    let inset: CGFloat
    let strength: Double
    @StateObject private var hover = Local(false)
    @ObservedObject private var preview = HoverPreview.shared
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let amount = !isEnabled ? 0 : (configuration.isPressed ? 0.16 : (hover.value || HoverPreview.on ? 0.09 : 0)) * strength
        configuration.label
            .background(tint(Color.primary.opacity(amount)).padding(inset))
            .contentShape(Rectangle())
            .onHover { h in withAnimation(Motion.easeOut(0.14)) { hover.value = h } }
            .animation(Motion.easeOut(0.1), value: configuration.isPressed)
    }

    @ViewBuilder private func tint(_ c: Color) -> some View {
        switch shape {
        case .circle: Circle().fill(c)
        case .capsule: Capsule().fill(c)
        case .rounded(let r): RoundedRectangle(cornerRadius: r, style: .continuous).fill(c)
        }
    }
}

/// For the live check's pictures: shows every hover tint as if the pointer were over it.
@MainActor final class HoverPreview: ObservableObject {
    static let shared = HoverPreview()
    @Published var on = false
    static var on: Bool {
        get { shared.on }
        set { shared.on = newValue }
    }
}

extension ButtonStyle where Self == HoverButtonStyle {
    /// An icon button: a round tint.
    static var hoverCircle: HoverButtonStyle { HoverButtonStyle(shape: .circle, inset: 2) }
    /// A tappable row in a grouped card: a faint rounded tint inset from the card's edges.
    static var hoverRow: HoverButtonStyle { HoverButtonStyle(shape: .rounded(9), inset: 3, strength: 0.6) }
    /// A text chip or link: a capsule tint.
    static var hoverCapsule: HoverButtonStyle { HoverButtonStyle(shape: .capsule) }
}
