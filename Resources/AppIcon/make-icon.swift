// Draws OpenDoro's app icon, a faceted violet glass hourglass on a charcoal tile, and builds AppIcon.icns.
//
//   swift Resources/AppIcon/make-icon.swift           # writes Resources/AppIcon.icns
//   swift Resources/AppIcon/make-icon.swift out.png   # writes just the 1024 px master, to look at
//
// The tile follows Apple's macOS icon grid: an 824 px rounded square, centred on a 1024 px canvas,
// with a soft shadow in the margin.
import AppKit
import CoreImage

let size: CGFloat = 1024
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
let tileRadius: CGFloat = 185

func rgb(_ hex: UInt32, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func gradient(_ stops: [(UInt32, CGFloat, CGFloat)]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: stops.map { rgb($0.0, $0.2) } as CFArray, locations: stops.map(\.1))!
}

/// The hourglass, in the canvas's flipped-y space (y grows downward): a cut-glass crystal with
/// straight, faceted sides that narrow to a waist, and softly rounded corners.
let outline: [(CGPoint, CGFloat)] = [
    (CGPoint(x: 334, y: 232), 34), (CGPoint(x: 690, y: 232), 34),   // top
    (CGPoint(x: 730, y: 302), 30),                                     // right shoulder
    (CGPoint(x: 548, y: 512), 16),                                     // right waist
    (CGPoint(x: 732, y: 722), 30),                                     // right lower shoulder
    (CGPoint(x: 692, y: 792), 34), (CGPoint(x: 332, y: 792), 34),   // bottom
    (CGPoint(x: 292, y: 722), 30),                                     // left lower shoulder
    (CGPoint(x: 476, y: 512), 16),                                     // left waist
    (CGPoint(x: 294, y: 302), 30),                                     // left shoulder
]

func hourglass() -> CGPath {
    let p = CGMutablePath()
    let n = outline.count
    let mid = { (a: CGPoint, b: CGPoint) in CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    p.move(to: mid(outline[n - 1].0, outline[0].0))
    for i in 0..<n {
        let (pt, r) = outline[i]
        p.addArc(tangent1End: pt, tangent2End: outline[(i + 1) % n].0, radius: r)
    }
    p.closeSubpath()
    return p
}

// The seams between facets, as curves running past the outline (the outline clips them).
/// Across the top bulb: the top face, seen from above, from its lower edge.
func topFaceSeam(_ p: CGMutablePath) {
    p.move(to: CGPoint(x: 250, y: 338))
    p.addCurve(to: CGPoint(x: 780, y: 300), control1: CGPoint(x: 420, y: 352), control2: CGPoint(x: 620, y: 336))
}
/// Down the top bulb, from the top face to the waist: lit on the left, in shade on the right.
func upperSeam(_ p: CGMutablePath) {
    p.move(to: CGPoint(x: 600, y: 330))
    p.addCurve(to: CGPoint(x: 514, y: 512), control1: CGPoint(x: 548, y: 390), control2: CGPoint(x: 568, y: 455))
}
/// Down the bottom bulb, from the waist to the base.
func lowerSeam(_ p: CGMutablePath) {
    p.move(to: CGPoint(x: 510, y: 512))
    p.addCurve(to: CGPoint(x: 446, y: 840), control1: CGPoint(x: 552, y: 610), control2: CGPoint(x: 452, y: 700))
}
func blurred(_ draw: (CGContext) -> Void, radius: CGFloat) -> CGImage {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: 1, y: -1)
    draw(ctx)
    let input = CIImage(cgImage: ctx.makeImage()!)
    let out = input.clampedToExtent().applyingGaussianBlur(sigma: radius).cropped(to: input.extent)
    return CIContext().createCGImage(out, from: input.extent)!
}

/// A vertical alpha mask for the canvas: `top` opacity at the top, fading to `bottom` at the bottom.
func verticalMask(top: CGFloat, bottom: CGFloat) -> CGImage {
    let gray = CGColorSpaceCreateDeviceGray()
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: gray,
                        bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    let g = CGGradient(colorsSpace: gray, colors: [CGColor(gray: top, alpha: 1), CGColor(gray: bottom, alpha: 1)] as CFArray,
                       locations: [0, 1])!
    ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: size), end: CGPoint(x: 0, y: 0), options: [])
    return ctx.makeImage()!
}

/// Draws an image made by `blurred` (top-down) into the top-down canvas, optionally through a mask.
func place(_ img: CGImage, in ctx: CGContext, mask: CGImage? = nil) {
    ctx.saveGState(); ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: 1, y: -1)
    let full = CGRect(x: 0, y: 0, width: size, height: size)
    if let mask { ctx.clip(to: full, mask: mask) }
    ctx.draw(img, in: full); ctx.restoreGState()
}

/// Fills one facet: the region `region` builds, clipped to the glass, with a linear gradient.
func facet(_ ctx: CGContext, _ region: (CGMutablePath) -> Void, _ stops: [(UInt32, CGFloat, CGFloat)],
           from: CGPoint, to: CGPoint) {
    let p = CGMutablePath(); region(p); p.closeSubpath()
    ctx.saveGState()
    ctx.addPath(p); ctx.clip()
    ctx.drawLinearGradient(gradient(stops), start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()
}

func render() -> CGImage {
    let ctx = CGContext(data: nil, width: Int(size), height: Int(size), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    // Draw top-down, like the reference artwork.
    ctx.translateBy(x: 0, y: size); ctx.scaleBy(x: 1, y: -1)
    let tilePath = CGPath(roundedRect: tile, cornerWidth: tileRadius, cornerHeight: tileRadius, transform: nil)

    // Tile shadow, in the canvas margin.
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: rgb(0x000000, 0.35))
    ctx.addPath(tilePath); ctx.setFillColor(rgb(0x222222)); ctx.fillPath()
    ctx.restoreGState()

    // A charcoal tile, a little lighter at the top, with a faint lit rim along its top edge.
    ctx.saveGState()
    ctx.addPath(tilePath); ctx.clip()
    ctx.drawLinearGradient(gradient([(0x2E2E2E, 0, 1), (0x1C1C1C, 1, 1)]),
                           start: CGPoint(x: 512, y: 100), end: CGPoint(x: 512, y: 924), options: [])
    let tileRim = blurred({ c in c.addPath(tilePath); c.setStrokeColor(rgb(0xFFFFFF, 0.16)); c.setLineWidth(5); c.strokePath() }, radius: 1)
    place(tileRim, in: ctx, mask: verticalMask(top: 1, bottom: 0))

    let glass = hourglass()

    // The crystal's shadow on the tile.
    let shadow = blurred({ c in
        c.translateBy(x: 0, y: 18); c.addPath(glass); c.setFillColor(rgb(0x000000, 0.55)); c.fillPath()
    }, radius: 20)
    place(shadow, in: ctx)

    ctx.saveGState()
    ctx.addPath(glass); ctx.clip()

    // Facets, lit from the upper left. The top bulb's left facet catches the light, its right one
    // is a mid violet; the bottom bulb is in deeper violet, lightening toward its base.
    // Painted back to front, so each facet's edge follows exactly one seam.
    let big: CGFloat = 2000
    let all: (CGMutablePath) -> Void = { p in p.addRect(CGRect(x: -big, y: -big, width: 2 * big, height: 2 * big)) }
    // Bottom bulb: the deepest violet, lightening toward the base.
    facet(ctx, all, [(0x4C1FAE, 0, 1), (0x6A3FC8, 0.5, 1), (0x9A78E6, 1, 1)],
          from: CGPoint(x: 590, y: 520), to: CGPoint(x: 640, y: 800))
    // Its left facet, a more saturated violet, lightening toward the lower left.
    facet(ctx, { p in
            let s = CGMutablePath(); lowerSeam(s); p.addPath(s)
            p.addLine(to: CGPoint(x: -big, y: 840)); p.addLine(to: CGPoint(x: -big, y: 512)); p.closeSubpath() },
          [(0x5E2AD4, 0, 1), (0x7A52DA, 0.55, 1), (0xA486E8, 1, 1)], from: CGPoint(x: 470, y: 520), to: CGPoint(x: 320, y: 770))
    // Top bulb: the right facet, in shade.
    facet(ctx, { p in p.addRect(CGRect(x: -big, y: -big, width: 2 * big, height: big + 512)) },
          [(0x8A5AEC, 0, 1), (0xA885F0, 1, 1)], from: CGPoint(x: 700, y: 320), to: CGPoint(x: 560, y: 500))
    // Its left facet, catching the light.
    facet(ctx, { p in
            let s = CGMutablePath(); upperSeam(s); p.addPath(s)
            p.addLine(to: CGPoint(x: -big, y: 512)); p.addLine(to: CGPoint(x: -big, y: 300)); p.addLine(to: CGPoint(x: 600, y: 300)); p.closeSubpath() },
          [(0xC7B1F5, 0, 1), (0xDCCEF9, 0.7, 1), (0xE9E0FB, 1, 1)], from: CGPoint(x: 330, y: 340), to: CGPoint(x: 500, y: 500))
    // The top face, seen from above.
    facet(ctx, { p in
            let s = CGMutablePath(); topFaceSeam(s); p.addPath(s)
            p.addLine(to: CGPoint(x: big, y: 300)); p.addLine(to: CGPoint(x: big, y: -big))
            p.addLine(to: CGPoint(x: -big, y: -big)); p.addLine(to: CGPoint(x: -big, y: 338)); p.closeSubpath() },
          [(0xD9CAF8, 0, 1), (0xBBA1F2, 0.6, 1), (0x9C75EE, 1, 1)], from: CGPoint(x: 300, y: 240), to: CGPoint(x: 730, y: 330))

    // Light glowing inside the glass, on the lit facet near the waist.
    ctx.drawRadialGradient(gradient([(0xF1EAFD, 0, 0.75), (0xF1EAFD, 1, 0)]),
                           startCenter: CGPoint(x: 470, y: 470), startRadius: 0,
                           endCenter: CGPoint(x: 470, y: 470), endRadius: 150, options: [])
    // And a little caught in the bottom-left facet.
    ctx.drawRadialGradient(gradient([(0xB9A0F2, 0, 0.45), (0xB9A0F2, 1, 0)]),
                           startCenter: CGPoint(x: 370, y: 700), startRadius: 0,
                           endCenter: CGPoint(x: 370, y: 700), endRadius: 120, options: [])

    // Seams: thin, bright lines where the facets meet, as on cut glass.
    let seams = blurred({ c in
        let p = CGMutablePath(); topFaceSeam(p); upperSeam(p); lowerSeam(p)
        p.move(to: CGPoint(x: 476, y: 512)); p.addLine(to: CGPoint(x: 548, y: 512))
        c.addPath(p); c.setStrokeColor(rgb(0xEDE5FC, 0.75)); c.setLineWidth(3.5); c.setLineCap(.round); c.strokePath()
    }, radius: 0.7)
    place(seams, in: ctx)
    // A light rim just inside the outline, brightest at the top: the glass's edge catching the light.
    let rim = blurred({ c in
        c.addPath(glass); c.setStrokeColor(rgb(0xE8DEFC, 0.8)); c.setLineWidth(7); c.strokePath()
    }, radius: 1)
    place(rim, in: ctx, mask: verticalMask(top: 0.9, bottom: 0.25))
    ctx.restoreGState()
    ctx.restoreGState()
    return ctx.makeImage()!
}

func writePNG(_ img: CGImage, _ url: URL) {
    let rep = NSBitmapImageRep(cgImage: img)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let master = render()
let args = CommandLine.arguments
if args.count > 1 {
    writePNG(master, URL(fileURLWithPath: args[1]))
    exit(0)
}

// AppIcon.icns, from every size macOS asks for.
let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let px = points * scale
    let ctx = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.interpolationQuality = .high
    ctx.draw(master, in: CGRect(x: 0, y: 0, width: px, height: px))
    writePNG(ctx.makeImage()!, iconset.appendingPathComponent("icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"))
}
let icns = here.deletingLastPathComponent().appendingPathComponent("AppIcon.icns")
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", icns.path]
try! task.run(); task.waitUntilExit()
print(task.terminationStatus == 0 ? "Wrote \(icns.path)" : "iconutil failed")
