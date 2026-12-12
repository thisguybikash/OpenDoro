import AppKit
import SwiftUI

// Drawing the app's icons (SF Symbols, see Icons.swift). Views give an icon a box size and a stroke
// weight; here they become the symbol's point size and font weight, so icons sit with text like
// any SF Symbol and take its colour.

enum IconMetrics {
    /// The default stroke weight, in points: regular, like 13-point text.
    static let weight: CGFloat = 1.4

    /// A symbol fills about 85% of its box at a point size equal to the box.
    static func pointSize(_ box: CGFloat) -> CGFloat { (box * 0.85).rounded(.toNearestOrAwayFromZero) }

    static func fontWeight(_ w: CGFloat) -> Font.Weight {
        switch w {
        case ..<1.3: return .light
        case ..<1.55: return .regular
        case ..<1.75: return .medium
        case ..<1.95: return .semibold
        default: return .bold
        }
    }

    static func nsWeight(_ w: CGFloat) -> NSFont.Weight {
        switch w {
        case ..<1.3: return .light
        case ..<1.55: return .regular
        case ..<1.75: return .medium
        case ..<1.95: return .semibold
        default: return .bold
        }
    }
}

extension Icon {
    /// The icon as a template image for AppKit (menus, the menu bar), `size` points square at most.
    @MainActor func image(size: CGFloat, weight: CGFloat = IconMetrics.weight) -> NSImage {
        let config = NSImage.SymbolConfiguration(pointSize: IconMetrics.pointSize(size), weight: IconMetrics.nsWeight(weight))
        let img = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) ?? NSImage()
        img.isTemplate = true
        return img
    }
}

/// An icon in a SwiftUI view, coloured by the foreground style, centred in a `size`-point box.
struct IconView: View {
    let icon: Icon
    var size: CGFloat = 16
    var weight: CGFloat = IconMetrics.weight

    init(_ icon: Icon, size: CGFloat = 16, weight: CGFloat = IconMetrics.weight) {
        self.icon = icon
        self.size = size
        self.weight = weight
    }

    var body: some View {
        Image(systemName: icon.symbol)
            .font(.system(size: IconMetrics.pointSize(size), weight: IconMetrics.fontWeight(weight)))
            .imageScale(.medium)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
