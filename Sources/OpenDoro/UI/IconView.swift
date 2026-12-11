import AppKit
import SwiftUI

// Drawing the app's icons (Hugeicons, in Icons.swift). Every icon is a stroke icon. Where an icon
// stands for something that's on (a switch, the running timer, a live streak), it's drawn in the
// accent colour; otherwise in a quiet grey.

extension Icon {
    /// The icon as a template image, `size` points square, so it takes the colour of the text
    /// around it like an SF Symbol. The stroke is `weight` points wide whatever the size, so small
    /// and large icons look equally heavy next to text.
    @MainActor func image(size: CGFloat, weight: CGFloat = IconMetrics.weight) -> NSImage {
        // The SVG is drawn on a 24-point grid, so scale the stroke to land at `weight` on screen.
        let sw = (min(max(weight * 24 / size, 1), 3) * 20).rounded() / 20
        let key = "\(self)-\(sw)-\(size)"
        if let cached = IconCache.images[key] { return cached }
        let svg = svgTemplate.replacingOccurrences(of: "{SW}", with: String(format: "%.2f", sw))
        let img = NSImage(data: Data(svg.utf8)) ?? NSImage()
        img.size = NSSize(width: size, height: size)
        img.isTemplate = true
        IconCache.images[key] = img
        return img
    }
}

enum IconMetrics {
    /// The stroke weight on screen, in points: close to the weight of 13-point regular text.
    static let weight: CGFloat = 1.4
}

@MainActor private enum IconCache {
    static var images: [String: NSImage] = [:]
}

/// An icon in a SwiftUI view, coloured by the foreground style.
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
        Image(nsImage: icon.image(size: size, weight: weight))
            .renderingMode(.template)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
