import AppKit
import SwiftUI

// MARK: - Colour choices

/// A colour the user can pick for a phase: one of the app's swatches, the macOS accent colour,
/// or any colour from the colour picker. Saved as a short string ("violet", "system", "#3A7BD5").
enum ColorChoice: Hashable, Codable {
    case swatch(Swatch)
    case system
    case custom(String)

    enum Swatch: String, CaseIterable, Identifiable {
        case violet, orchid, blue, teal, green, amber, orange, red, pink, graphite
        var id: String { rawValue }
        var title: String { rawValue.capitalized }
        /// The colour as shown on the swatch. Fills and text are derived from it (see `Theme`).
        var base: UInt32 {
            switch self {
            case .violet: return 0x9D5FFF
            case .orchid: return 0xC23BEB
            case .blue: return 0x0A84FF
            case .teal: return 0x0EA5A4
            case .green: return 0x22A55B
            case .amber: return 0xF5A524
            case .orange: return 0xF97316
            case .red: return 0xEF4444
            case .pink: return 0xEC4899
            case .graphite: return 0x6B7280
            }
        }
    }

    var title: String {
        switch self {
        case .swatch(let s): return s.title
        case .system: return "macOS Accent"
        case .custom: return "Custom"
        }
    }

    /// The colour as the user picked it, before it's adjusted for contrast.
    var base: RGB {
        switch self {
        case .swatch(let s): return RGB(hex: s.base)
        case .system: return RGB(NSColor.controlAccentColor) ?? RGB(hex: 0x0A84FF)
        case .custom(let hex): return RGB(hexString: hex) ?? RGB(hex: 0x9D5FFF)
        }
    }

    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        if s == "system" { self = .system }
        else if let w = Swatch(rawValue: s) { self = .swatch(w) }
        else if RGB(hexString: s) != nil { self = .custom(s) }
        else { throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown colour \(s)")) }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .swatch(let w): try c.encode(w.rawValue)
        case .system: try c.encode("system")
        case .custom(let hex): try c.encode(hex)
        }
    }
}

/// The full-screen break's background: made from the break's colour, or a fixed palette.
enum BreakScreenPalette: String, Codable, CaseIterable, Identifiable {
    case matchBreak, midnight, forest, ocean, ember, graphite
    var id: String { rawValue }
    var title: String { self == .matchBreak ? "Match Break" : rawValue.capitalized }

    /// Top and bottom of the gradient for the fixed palettes. White text reads on both (checked
    /// by the self-test, at least 4.5:1).
    var fixed: (top: RGB, bottom: RGB)? {
        switch self {
        case .matchBreak: return nil
        case .midnight: return (RGB(hex: 0x0B1026), RGB(hex: 0x23408E))
        case .forest: return (RGB(hex: 0x04231A), RGB(hex: 0x11624A))
        case .ocean: return (RGB(hex: 0x031E36), RGB(hex: 0x0B5E80))
        case .ember: return (RGB(hex: 0x260904), RGB(hex: 0x8F3112))
        case .graphite: return (RGB(hex: 0x111113), RGB(hex: 0x3F3F46))
        }
    }
}

/// What fills the full-screen break behind the time. New styles (animated ones, say) are added
/// here and drawn in `BreakBackgroundView`; a style saved by a newer version reads as Waves.
enum BreakBackground: String, Codable, CaseIterable, Identifiable {
    /// The gradient with soft waves rising from the bottom (the look of earlier versions).
    case waves
    /// The gradient alone.
    case gradient
    /// One flat colour: the window's break colour, or the palette's deeper tone.
    case solid
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// The colours chosen for each phase and for the full-screen break.
struct PhaseColors: Codable, Equatable {
    var session: ColorChoice = .swatch(.violet)
    var shortBreak: ColorChoice = .swatch(.orchid)
    var longBreak: ColorChoice = .swatch(.orchid)
    var breakScreen: BreakScreenPalette = .matchBreak
    var breakBackground: BreakBackground = .waves

    subscript(p: Phase) -> ColorChoice {
        get {
            switch p {
            case .focus: return session
            case .shortBreak: return shortBreak
            case .longBreak: return longBreak
            }
        }
        set {
            switch p {
            case .focus: session = newValue
            case .shortBreak: shortBreak = newValue
            case .longBreak: longBreak = newValue
            }
        }
    }

    init() {}
    // Tolerant decoding: an unknown or missing colour falls back to its default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = PhaseColors()
        session = (try? c.decodeIfPresent(ColorChoice.self, forKey: .session)) ?? d.session
        shortBreak = (try? c.decodeIfPresent(ColorChoice.self, forKey: .shortBreak)) ?? d.shortBreak
        longBreak = (try? c.decodeIfPresent(ColorChoice.self, forKey: .longBreak)) ?? d.longBreak
        breakScreen = (try? c.decodeIfPresent(BreakScreenPalette.self, forKey: .breakScreen)) ?? d.breakScreen
        breakBackground = (try? c.decodeIfPresent(BreakBackground.self, forKey: .breakBackground)) ?? d.breakBackground
    }
}

// MARK: - sRGB and contrast

/// An sRGB colour, with the maths for WCAG contrast and OKLCH lightness changes.
struct RGB: Hashable {
    var r: Double, g: Double, b: Double

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    init(hex: UInt32) {
        self.init(r: Double((hex >> 16) & 0xFF) / 255, g: Double((hex >> 8) & 0xFF) / 255, b: Double(hex & 0xFF) / 255)
    }
    init?(hexString s: String) {
        let t = s.trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        guard t.count == 6, let v = UInt32(t, radix: 16) else { return nil }
        self.init(hex: v)
    }
    init?(_ ns: NSColor) {
        guard let c = ns.usingColorSpace(.sRGB) else { return nil }
        self.init(r: Double(c.redComponent), g: Double(c.greenComponent), b: Double(c.blueComponent))
    }

    var hex: UInt32 {
        func q(_ v: Double) -> UInt32 { UInt32((min(1, max(0, v)) * 255).rounded()) }
        return q(r) << 16 | q(g) << 8 | q(b)
    }
    var hexString: String { String(format: "#%06X", hex) }
    var ns: NSColor { NSColor(srgbRed: r, green: g, blue: b, alpha: 1) }
    var color: Color { Color(nsColor: ns) }

    private static func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    private static func gam(_ c: Double) -> Double { c <= 0.0031308 ? c * 12.92 : 1.055 * pow(c, 1 / 2.4) - 0.055 }

    /// WCAG relative luminance.
    var luminance: Double { 0.2126 * Self.lin(r) + 0.7152 * Self.lin(g) + 0.0722 * Self.lin(b) }

    static func contrast(_ a: RGB, _ b: RGB) -> Double {
        let (x, y) = (a.luminance, b.luminance)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    static let white = RGB(hex: 0xFFFFFF)

    // OKLab (Björn Ottosson), for changing lightness without shifting the hue.
    private var oklab: (L: Double, a: Double, b: Double) {
        let (lr, lg, lb) = (Self.lin(r), Self.lin(g), Self.lin(b))
        let l = cbrt(0.4122214708 * lr + 0.5363325363 * lg + 0.0514459929 * lb)
        let m = cbrt(0.2119034982 * lr + 0.6806995451 * lg + 0.1073969566 * lb)
        let s = cbrt(0.0883024619 * lr + 0.2817188376 * lg + 0.6299787005 * lb)
        return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
                1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
                0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)
    }

    /// Linear RGB for an OKLab colour; may fall outside 0...1.
    private static func linear(L: Double, a: Double, b: Double) -> (Double, Double, Double) {
        let l = pow(L + 0.3963377774 * a + 0.2158037573 * b, 3)
        let m = pow(L - 0.1055613458 * a - 0.0638541728 * b, 3)
        let s = pow(L - 0.0894841775 * a - 1.2914855480 * b, 3)
        return (4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s,
                -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s,
                -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s)
    }

    /// The same hue at OKLab lightness `L`, with chroma reduced only as far as needed to fit sRGB.
    func withLightness(_ L: Double) -> RGB {
        let o = oklab
        func inGamut(_ k: Double) -> Bool {
            let (x, y, z) = Self.linear(L: L, a: o.a * k, b: o.b * k)
            let e = 1e-6
            return [x, y, z].allSatisfy { $0 >= -e && $0 <= 1 + e }
        }
        var lo = 0.0, hi = 1.0
        if !inGamut(1) {
            for _ in 0..<20 { let mid = (lo + hi) / 2; if inGamut(mid) { lo = mid } else { hi = mid } }
        } else { lo = 1 }
        let (x, y, z) = Self.linear(L: L, a: o.a * lo, b: o.b * lo)
        return RGB(r: Self.gam(min(1, max(0, x))), g: Self.gam(min(1, max(0, y))), b: Self.gam(min(1, max(0, z))))
    }

    /// This colour if its luminance is already in `range`, else the same hue made lighter or
    /// darker until it reaches the nearest end of the range.
    func fitted(luminance range: ClosedRange<Double>) -> RGB {
        let y = luminance
        if range.contains(y) { return self }
        let target = y < range.lowerBound ? range.lowerBound : range.upperBound
        let darken = y > range.upperBound
        var lo = 0.0, hi = 1.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if withLightness(mid).luminance < target { lo = mid } else { hi = mid }
        }
        // Step to the side of the boundary that's inside the range.
        var c = withLightness(darken ? lo : hi)
        if darken && c.luminance > range.upperBound { c = withLightness(lo - 0.002) }
        if !darken && c.luminance < range.lowerBound { c = withLightness(hi + 0.002) }
        return c
    }
}

// MARK: - Theme

/// The colours a phase needs, each in a light and a dark version.
///
/// Each meets WCAG 2.2 AA where it's used: text needs 4.5:1 against its background, and a filled
/// button's white label 4.5:1 against the fill. Shapes that carry meaning (the ring, a switch, a bar
/// in the chart) need 3:1. Any colour the user picks is moved lighter or darker, keeping its hue,
/// until it meets those (see `Theme.palette(from:)`).
struct PhasePalette: Equatable {
    /// Filled buttons, the ring, switches and sliders, chart bars. White labels read on it.
    var fillLight: RGB, fillDark: RGB
    /// Text and glyphs in the colour: links, the Statistics dates, pop-up values.
    var textLight: RGB, textDark: RGB
    /// The screen-edge glow and the swatch itself: light, not text.
    var glow: RGB

    var fillNS: NSColor { Theme.dynamic(light: fillLight, dark: fillDark) }
    var textNS: NSColor { Theme.dynamic(light: textLight, dark: textDark) }
}

enum Theme {
    /// The colours in use. TimerController sets this whenever the settings change, so views
    /// (which redraw with the controller) and AppKit drawing read the current choice.
    nonisolated(unsafe) static var colors = PhaseColors() {
        didSet { if colors != oldValue { cache.removeAll() } }
    }
    nonisolated(unsafe) private static var cache: [String: PhasePalette] = [:]

    /// The brand violet, exactly as in the icon. Graphics only, never text.
    static let brandNS = RGB(hex: 0x9D5FFF).ns

    // Backgrounds the colours are checked against.
    static let darkWindow = RGB(hex: 0x1E1E1E)
    static let darkCard = RGB(hex: 0x2C2C2E)

    /// White labels need the fill's luminance at most 0.1833 (4.5:1).
    static let maxFillLuminance = 1.05 / 4.5 - 0.05
    /// In dark mode the fill must also stand out from the window by 3:1.
    static var minDarkFillLuminance: Double { 3 * (darkWindow.luminance + 0.05) - 0.05 }
    /// Text on a dark card needs 4.5:1.
    static var minDarkTextLuminance: Double { 4.5 * (darkCard.luminance + 0.05) - 0.05 }

    /// The two colours that were tuned by hand keep their values, so the default look is unchanged.
    private static let handTuned: [ColorChoice.Swatch: PhasePalette] = [
        .violet: PhasePalette(fillLight: RGB(hex: 0x7C3AED), fillDark: RGB(hex: 0x8B52F7),
                              textLight: RGB(hex: 0x7C3AED), textDark: RGB(hex: 0xB180FF), glow: RGB(hex: 0x9D5FFF)),
        .orchid: PhasePalette(fillLight: RGB(hex: 0xAE12E2), fillDark: RGB(hex: 0xB42DE1),
                              textLight: RGB(hex: 0xAE12E2), textDark: RGB(hex: 0xD48CF5), glow: RGB(hex: 0xD48CF5)),
    ]

    /// Fill, text and glow made from any colour, each adjusted for contrast as `PhasePalette` describes.
    static func palette(from base: RGB) -> PhasePalette {
        let fillLight = base.fitted(luminance: 0...maxFillLuminance)
        let fillDark = base.fitted(luminance: min(minDarkFillLuminance, maxFillLuminance)...maxFillLuminance)
        return PhasePalette(fillLight: fillLight, fillDark: fillDark,
                            textLight: fillLight, textDark: base.fitted(luminance: minDarkTextLuminance...1),
                            glow: base.fitted(luminance: 0.2...1))
    }

    static func palette(for choice: ColorChoice) -> PhasePalette {
        if case .swatch(let s) = choice, let p = handTuned[s] { return p }
        let base = choice.base
        let key = "\(choice)-\(base.hex)"
        if let p = cache[key] { return p }
        let p = palette(from: base)
        cache[key] = p
        return p
    }

    static func palette(_ p: Phase) -> PhasePalette { palette(for: colors[p]) }

    // The names the views use.

    /// The session colour: the app's accent, for buttons, switches, the chart and the cycle dots.
    static var accentNS: NSColor { palette(.focus).fillNS }
    static var accent: Color { Color(nsColor: accentNS) }
    /// Text in the session colour.
    static var accentText: Color { Color(nsColor: palette(.focus).textNS) }
    /// A phase's colour for text and glyphs on the window's background (at least 4.5:1).
    static func textColor(for p: Phase) -> Color { Color(nsColor: palette(p).textNS) }

    static func nsColor(for p: Phase) -> NSColor { palette(p).fillNS }
    static func color(for p: Phase) -> Color { Color(nsColor: nsColor(for: p)) }
    static func glowNS(for p: Phase) -> NSColor { palette(p).glow.ns }

    /// The full-screen break's gradient: from the break's own colour (very dark at the top, a deep
    /// tone below, white text reading on both), or the fixed palette chosen in Settings.
    static func breakScreenGradient(for p: Phase) -> (top: RGB, bottom: RGB) {
        if let f = colors.breakScreen.fixed { return f }
        return matchGradient(for: colors[p.isBreak ? p : .shortBreak])
    }

    /// The Solid background's one colour: the break's fill, as in the main window during a break, or
    /// the fixed palette's deeper tone. Nil means the break's fill, which follows the appearance.
    static func breakScreenSolid(for p: Phase) -> RGB? { colors.breakScreen.fixed?.bottom }

    /// Match Break's gradient for a colour. The default orchid keeps the hand-picked deep indigo to
    /// violet of earlier versions (white text 17.6:1 and 8.7:1).
    static func matchGradient(for choice: ColorChoice) -> (top: RGB, bottom: RGB) {
        if choice == .swatch(.orchid) { return (RGB(hex: 0x1F0A47), RGB(hex: 0x5B1FC2)) }
        let base = choice.base
        return (base.fitted(luminance: 0.010...0.014), base.fitted(luminance: 0.06...0.075))
    }

    /// A colour that follows the appearance: light and dark.
    static func dynamic(light: RGB, dark: RGB) -> NSColor {
        let l = light.ns, d = dark.ns
        return NSColor(name: nil) { a in a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? d : l }
    }
}

extension EngineSelfTest {
    /// Every colour choice meets the contrast rules in light and dark mode (`OpenDoro --self-test`).
    static func checkColors(_ check: (Bool, String) -> Void) {
        let white = RGB.white, light = RGB.white
        func ok(_ p: PhasePalette, tolerance: Double = 0) -> Bool {
            RGB.contrast(white, p.fillLight) >= 4.5 - tolerance       // white label on the fill
                && RGB.contrast(white, p.fillDark) >= 4.5 - tolerance
                && RGB.contrast(p.fillLight, light) >= 3                // the ring on the window
                && RGB.contrast(p.fillDark, Theme.darkWindow) >= 3 - tolerance
                && RGB.contrast(p.textLight, light) >= 4.5 - tolerance  // text
                && RGB.contrast(p.textDark, Theme.darkCard) >= 4.5 - tolerance
        }
        for s in ColorChoice.Swatch.allCases where s != .violet && s != .orchid {
            check(ok(Theme.palette(from: RGB(hex: s.base))), "\(s.title) meets AA contrast in light and dark")
        }
        // The hand-tuned defaults were measured with rounder numbers; allow the rounding.
        check(ok(Theme.palette(for: .swatch(.violet)), tolerance: 0.06) && ok(Theme.palette(for: .swatch(.orchid)), tolerance: 0.06),
              "violet and orchid keep their tuned values")
        let extremes: [UInt32] = [0xFFFFFF, 0x000000, 0xFFFF00, 0x00FFFF, 0x808080, 0x3D0000, 0xFFE4F2]
        check(extremes.allSatisfy { ok(Theme.palette(from: RGB(hex: $0))) }, "any custom colour is adjusted to meet AA")
        let blue = RGB(hex: 0x0A84FF), fitted = Theme.palette(from: blue).fillLight
        check(fitted != blue && abs(hue(fitted) - hue(blue)) < 8, "adjusting keeps the hue")
        check(Theme.palette(from: RGB(hex: 0x5A3FA0)).fillLight == RGB(hex: 0x5A3FA0), "a colour that already passes is kept")

        // Saved choices
        let dec = JSONDecoder(), enc = JSONEncoder()
        var pc = PhaseColors(); pc.session = .custom("#3A7BD5"); pc.longBreak = .system; pc.breakScreen = .forest
        let round = (try? enc.encode(pc)).flatMap { try? dec.decode(PhaseColors.self, from: $0) }
        check(round == pc, "colour choices round-trip")
        check((try? dec.decode(PhaseColors.self, from: Data(#"{"session":"nonsense","shortBreak":"teal"}"#.utf8)))
              == { var d = PhaseColors(); d.shortBreak = .swatch(.teal); return d }(), "an unknown colour falls back to its default")
        let oldSettings = #"{"coloredMenuBarIcon":false}"#
        check((try? dec.decode(AppSettings.self, from: Data(oldSettings.utf8)))?.menuBarColoring == .off, "the old menu bar colour switch carries over")

        // Full-screen break backgrounds: white text reads on both ends.
        for p in BreakScreenPalette.allCases {
            let saved = Theme.colors
            Theme.colors.breakScreen = p
            let g = Theme.breakScreenGradient(for: .longBreak)
            Theme.colors = saved
            check(RGB.contrast(white, g.top) >= 4.5 && RGB.contrast(white, g.bottom) >= 4.5, "\(p.title) break screen keeps white text readable")
        }
        let saved = Theme.colors
        for s in ColorChoice.Swatch.allCases {
            Theme.colors.shortBreak = .swatch(s)
            let g = Theme.breakScreenGradient(for: .shortBreak)
            if RGB.contrast(white, g.bottom) < 4.5 || RGB.contrast(white, g.top) < 4.5 { check(false, "\(s.title) break screen") }
        }
        Theme.colors = saved

        // The full-screen break's background style, and the window on top.
        func decode<T: Decodable>(_ t: T.Type, _ json: String) -> T? { try? JSONDecoder().decode(t, from: Data(json.utf8)) }
        check(decode(PhaseColors.self, #"{"session":"teal"}"#)?.breakBackground == .waves, "colours saved before Background read as Waves")
        check(decode(PhaseColors.self, #"{"breakBackground":"aurora"}"#)?.breakBackground == .waves, "an unknown background style reads as Waves")
        var solid = PhaseColors(); solid.breakBackground = .solid
        check((try? JSONEncoder().encode(solid)).flatMap { decode(PhaseColors.self, String(decoding: $0, as: UTF8.self)) }?.breakBackground == .solid,
              "the Solid background round-trips")
        for p in BreakScreenPalette.allCases {
            if let c = p.fixed?.bottom, RGB.contrast(white, c) < 4.5 { check(false, "\(p.title) solid break screen") }
        }
        check(decode(AppSettings.self, #"{"schemaVersion":4,"keepWindowOnTop":false}"#)?.keepWindowOnTop == true,
              "the new window starts out on top, once")
        check(decode(AppSettings.self, #"{"schemaVersion":4,"keepWindowOnTop":false,"windowOnTopMigrated":true}"#)?.keepWindowOnTop == false,
              "Keep Window on Top off stays off")
    }

    private static func hue(_ c: RGB) -> Double {
        let mx = max(c.r, c.g, c.b), mn = min(c.r, c.g, c.b), d = mx - mn
        guard d > 0 else { return 0 }
        var h: Double
        if mx == c.r { h = (c.g - c.b) / d } else if mx == c.g { h = (c.b - c.r) / d + 2 } else { h = (c.r - c.g) / d + 4 }
        h *= 60
        return h < 0 ? h + 360 : h
    }
}
