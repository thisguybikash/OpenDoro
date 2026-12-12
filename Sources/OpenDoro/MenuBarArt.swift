import AppKit

/// The menu bar icon's drawings, in one visual language: a progress ring about 16 points across
/// with a 2.5-point line and round ends, which fills anticlockwise from 12 o'clock and leaves a
/// small gap on each side between the filled part and the faint track; two rounded bars for
/// Paused; and the time in medium monospaced digits.
///
/// Without a colour each image is a template, so macOS draws it in the menu bar's own colour
/// (the track is the same colour, faint). With a colour it's drawn in that colour.
enum MenuBarArt {
    /// The height of every image: the menu bar's own icon size.
    static let height: CGFloat = 22
    static let lineWidth: CGFloat = 2.5
    /// How faint the unfilled part of a ring or bar is.
    static let trackAlpha: CGFloat = 0.28

    static var timeFont: NSFont { NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .medium) }

    // MARK: Ring

    /// The ring, filled to `progress` (0 to 1). Empty before Start, full at the end.
    static func ring(progress: Double, tint: NSColor?) -> NSImage {
        image(width: height, tint: tint) { r, ink in
            let c = NSPoint(x: r.midX, y: r.midY)
            let radius = (16 - lineWidth) / 2
            let p = CGFloat(min(1, max(0, progress)))
            func arc(from a: CGFloat, to b: CGFloat, alpha: CGFloat) {
                let path = NSBezierPath()
                path.appendArc(withCenter: c, radius: radius, startAngle: a, endAngle: b, clockwise: false)
                path.lineWidth = lineWidth
                path.lineCapStyle = .round
                ink.withAlphaComponent(alpha).setStroke()
                path.stroke()
            }
            // The gap is one line width plus a hair, measured along the ring, so the round ends
            // of the two parts never touch.
            let gap = (lineWidth + 1.2) / radius * 180 / .pi
            let sweep = 360 * p
            if p <= 0.001 {
                arc(from: 0, to: 360, alpha: trackAlpha)
            } else if p >= 0.999 {
                arc(from: 0, to: 360, alpha: 1)
            } else {
                arc(from: 90, to: 90 + sweep, alpha: 1)
                // The track, only where there's room for it between the gaps.
                if 360 - sweep > 2 * gap + 1 { arc(from: 90 + sweep + gap, to: 450 - gap, alpha: trackAlpha) }
            }
        }
    }

    /// Paused: two rounded bars, the height of the ring's opening.
    static func pause(tint: NSColor?) -> NSImage {
        image(width: height, tint: tint) { r, ink in
            let w: CGFloat = 2.6, h: CGFloat = 10, gap: CGFloat = 2.6
            ink.setFill()
            for i in 0..<2 {
                let x = r.midX - gap / 2 - w + CGFloat(i) * (w + gap)
                NSBezierPath(roundedRect: NSRect(x: x, y: r.midY - h / 2, width: w, height: h), xRadius: w / 2, yRadius: w / 2).fill()
            }
        }
    }

    // MARK: Bar

    /// A short capsule that fills left to right, with a gap before the faint rest, like the ring.
    static func bar(progress: Double, tint: NSColor?) -> NSImage {
        image(width: 26, tint: tint) { r, ink in
            let h: CGFloat = 6, gap: CGFloat = 2
            let track = NSRect(x: 2, y: r.midY - h / 2, width: r.width - 4, height: h)
            let p = CGFloat(min(1, max(0, progress)))
            func capsule(_ rect: NSRect, _ alpha: CGFloat) {
                guard rect.width > 0 else { return }
                ink.withAlphaComponent(alpha).setFill()
                NSBezierPath(roundedRect: rect, xRadius: h / 2, yRadius: h / 2).fill()
            }
            if p <= 0.001 { capsule(track, trackAlpha); return }
            let filled = max(h, track.width * p)
            capsule(NSRect(x: track.minX, y: track.minY, width: filled, height: h), 1)
            let rest = track.maxX - (track.minX + filled + gap)
            if rest >= h { capsule(NSRect(x: track.maxX - rest, y: track.minY, width: rest, height: h), trackAlpha) }
        }
    }

    // MARK: Time in a shape

    /// The Default icon, as in Flow: the time in white on a capsule 16 points tall, sized for the
    /// widest time so the menu bar never shifts as digits change (44 points for "00:00", in 11.5-point
    /// semibold digits). Without a
    /// colour the capsule is a faint wash of the menu bar's own colour (14%), with the time in the
    /// menu bar's text colour; with one (a break, or Menu Bar Colour set to Always) it's filled with
    /// that colour and the time is white. Before Start and while paused the time is dimmer.
    static func pill(time: String, active: Bool, tint: NSColor?) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 11.5, weight: .semibold)
        let widest = time.count > 5 ? "00:00:00" : "00:00"
        let tw = ceil((widest as NSString).size(withAttributes: [.font: font]).width)
        return image(width: tw + 9, tint: tint) { r, ink in
            let h: CGFloat = 16
            let box = NSRect(x: 0, y: (r.height - h) / 2, width: r.width, height: h)
            let capsule = NSBezierPath(roundedRect: box, xRadius: h / 2, yRadius: h / 2)
            (tint ?? ink.withAlphaComponent(0.14)).setFill()
            capsule.fill()
            let ts = (time as NSString).size(withAttributes: [.font: font])
            let textColour = (tint == nil ? ink : NSColor.white).withAlphaComponent(active ? 1 : 0.55)
            (time as NSString).draw(at: NSPoint(x: (r.width - ts.width) / 2, y: box.minY + (h - ts.height) / 2),
                                    withAttributes: [.font: font, .foregroundColor: textColour])
        }
    }

    /// The time in a rounded rectangle, sized to the text. Filled while running, outlined while stopped.
    static func solid(text: String, filled: Bool, tint: NSColor?) -> NSImage {
        let font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        let tw = ceil((text as NSString).size(withAttributes: [.font: font]).width)
        return shape(text, font: font, width: tw + 14, shapeHeight: 17, radius: 4.5, filled: filled, tint: tint)
    }

    private static func shape(_ text: String, font: NSFont, width: CGFloat, shapeHeight: CGFloat, radius: CGFloat,
                              filled: Bool, tint: NSColor?) -> NSImage {
        image(width: width, tint: tint) { r, ink in
            let box = NSRect(x: 0, y: (r.height - shapeHeight) / 2, width: r.width, height: shapeHeight)
            let ts = (text as NSString).size(withAttributes: [.font: font])
            let origin = NSPoint(x: (r.width - ts.width) / 2, y: box.minY + (shapeHeight - ts.height) / 2)
            if filled {
                ink.setFill()
                NSBezierPath(roundedRect: box, xRadius: radius, yRadius: radius).fill()
                if tint == nil {
                    // Template: cut the digits out so the menu bar shows through them.
                    NSGraphicsContext.current?.compositingOperation = .destinationOut
                    (text as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: NSColor.black])
                } else {
                    (text as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: NSColor.white])
                }
            } else {
                let outline = NSBezierPath(roundedRect: box.insetBy(dx: 0.75, dy: 0.75), xRadius: radius - 0.75, yRadius: radius - 0.75)
                outline.lineWidth = 1.5
                ink.setStroke()
                outline.stroke()
                (text as NSString).draw(at: origin, withAttributes: [.font: font, .foregroundColor: ink])
            }
        }
    }

    // MARK: Helper

    /// An image `width` × 22 points, drawn in black as a template, or in the colour given.
    private static func image(width: CGFloat, tint: NSColor?, _ draw: @escaping (NSRect, NSColor) -> Void) -> NSImage {
        let img = NSImage(size: NSSize(width: width, height: height), flipped: false) { r in
            draw(r, tint ?? .black)
            return true
        }
        img.isTemplate = tint == nil
        img.accessibilityDescription = "OpenDoro"
        return img
    }
}
