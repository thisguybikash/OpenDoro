import AppKit
import SwiftUI

// MARK: - Settings (mirrors Flow's SettingsStore keys)

enum AppearanceMode: String, Codable, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

enum MenuBarIconStyle: String, Codable, CaseIterable, Identifiable {
    case pill, `default`, classic, solid, circular, progressBar
    var id: String { rawValue }
    var title: String {
        switch self {
        case .pill: return "Pill"
        case .default: return "Default"
        case .classic: return "Classic"
        case .solid: return "Solid"
        case .circular: return "Circular"
        case .progressBar: return "Progress bar"
        }
    }
}

enum WebListType: String, Codable, CaseIterable, Identifiable {
    case block, allow
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

struct DurationConfig: Codable, Equatable, Hashable {
    var focusMinutes: Int = 25
    var shortBreakMinutes: Int = 5
    var longBreakMinutes: Int = 30
    var cycle: Int = 4
    var startBreakAutomatically = false
    var startSessionsAutomatically = false

    func minutes(for p: Phase) -> Int {
        switch p {
        case .focus: return focusMinutes
        case .shortBreak: return shortBreakMinutes
        case .longBreak: return longBreakMinutes
        }
    }
    mutating func set(_ m: Int, for p: Phase) {
        let v = min(90, max(1, m))
        switch p {
        case .focus: focusMinutes = v
        case .shortBreak: shortBreakMinutes = v
        case .longBreak: longBreakMinutes = v
        }
    }

    static let presetMinutes: [Phase: [Int]] = [
        .focus: [15, 20, 25, 30, 45, 50, 60, 90],
        .shortBreak: [5, 10],
        .longBreak: [15, 20, 30],
    ]
}

/// Old key names, from before "Flow" was renamed to "Session". Read only, never written.
private enum LegacyKeys: String, CodingKey {
    case flowMinutes, startFlowAutomatically, flowCompleteSound, titleInMenuBarIcon
}

extension DurationConfig {
    // Tolerant decoding: new key, then the pre-rename key, then the default.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let old = try decoder.container(keyedBy: LegacyKeys.self)
        let d = DurationConfig()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        func v<T: Decodable>(_ k: CodingKeys, _ legacy: LegacyKeys, _ def: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: k)) ?? (try? old.decodeIfPresent(T.self, forKey: legacy)) ?? def
        }
        focusMinutes = v(.focusMinutes, .flowMinutes, d.focusMinutes)
        shortBreakMinutes = v(.shortBreakMinutes, d.shortBreakMinutes)
        longBreakMinutes = v(.longBreakMinutes, d.longBreakMinutes)
        cycle = v(.cycle, d.cycle)
        startBreakAutomatically = v(.startBreakAutomatically, d.startBreakAutomatically)
        startSessionsAutomatically = v(.startSessionsAutomatically, .startFlowAutomatically, d.startSessionsAutomatically)
    }
}

struct AppSettings: Codable, Equatable {
    /// Version of the saved data layout (see `Migration`).
    static let currentSchemaVersion = 3
    var schemaVersion = AppSettings.currentSchemaVersion
    // Sessions
    var durations = DurationConfig()
    var enableCommitmentMode = false
    // Launch
    var launchAtLogin = false
    var showWindowAtLaunch = true
    var resetCycleAtLaunch = false
    var startTimerAtLaunch = false
    // Appearance / windows
    var appearance: AppearanceMode = .system
    var fullscreenAtStartOfBreak = false
    var hideWindowOnTimerStart = false
    var keepWindowOnTop = false
    // Menu bar
    var menuBarIconStyle: MenuBarIconStyle = .pill
    var menuBarPillMigrated = true
    var coloredMenuBarIcon = true
    var labelInMenuBarIcon = false
    // Notifications and sound
    var allowNotifications = true
    var sessionCompleteSound = "Glass"
    var breakCompleteSound = "Hero"
    var notificationsVolume: Double = 0.8
    var showMotivationalQuotes = true
    var glowScreenEdgesOnCompletion = true
    var enableTickingSound = false
    var tickingVolume: Double = 0.3
    // Blocker
    var enableAppBlocking = false
    var blockedAppBundleIDs: [String] = []
    var enableWebBlocking = false
    var webListType: WebListType = .block
    var webEntries: [String] = ["facebook", "instagram", "x.com", "reddit", "youtube"]
    var webBrowsers: [String] = Browser.all.map(\.bundleID)
    // Calendar
    var syncWithCalendar = false
    var calendarIdentifier: String?
    // Keyboard shortcuts
    var enableGlobalHotkeys = false
    var hotkeys: [HotkeyAction: KeyCombo] = [:]

    init() {}
    // Tolerant decoding: unknown/missing keys fall back to defaults.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let old = try decoder.container(keyedBy: LegacyKeys.self)
        let d = AppSettings()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        func v<T: Decodable>(_ k: CodingKeys, _ legacy: LegacyKeys, _ def: T) -> T {
            (try? c.decodeIfPresent(T.self, forKey: k)) ?? (try? old.decodeIfPresent(T.self, forKey: legacy)) ?? def
        }
        // Settings saved before versioning count as version 1.
        schemaVersion = v(.schemaVersion, 1)
        durations = v(.durations, d.durations)
        enableCommitmentMode = v(.enableCommitmentMode, d.enableCommitmentMode)
        launchAtLogin = v(.launchAtLogin, d.launchAtLogin)
        showWindowAtLaunch = v(.showWindowAtLaunch, d.showWindowAtLaunch)
        resetCycleAtLaunch = v(.resetCycleAtLaunch, d.resetCycleAtLaunch)
        startTimerAtLaunch = v(.startTimerAtLaunch, d.startTimerAtLaunch)
        appearance = v(.appearance, d.appearance)
        fullscreenAtStartOfBreak = v(.fullscreenAtStartOfBreak, d.fullscreenAtStartOfBreak)
        hideWindowOnTimerStart = v(.hideWindowOnTimerStart, d.hideWindowOnTimerStart)
        keepWindowOnTop = v(.keepWindowOnTop, d.keepWindowOnTop)
        menuBarIconStyle = v(.menuBarIconStyle, d.menuBarIconStyle)
        // One-time switch to the new pill timer for settings saved before it existed.
        menuBarPillMigrated = v(.menuBarPillMigrated, false)
        if !menuBarPillMigrated { menuBarIconStyle = .pill; menuBarPillMigrated = true }
        glowScreenEdgesOnCompletion = v(.glowScreenEdgesOnCompletion, d.glowScreenEdgesOnCompletion)
        coloredMenuBarIcon = v(.coloredMenuBarIcon, d.coloredMenuBarIcon)
        labelInMenuBarIcon = v(.labelInMenuBarIcon, .titleInMenuBarIcon, d.labelInMenuBarIcon)
        allowNotifications = v(.allowNotifications, d.allowNotifications)
        sessionCompleteSound = v(.sessionCompleteSound, .flowCompleteSound, d.sessionCompleteSound)
        breakCompleteSound = v(.breakCompleteSound, d.breakCompleteSound)
        notificationsVolume = v(.notificationsVolume, d.notificationsVolume)
        showMotivationalQuotes = v(.showMotivationalQuotes, d.showMotivationalQuotes)
        enableTickingSound = v(.enableTickingSound, d.enableTickingSound)
        tickingVolume = v(.tickingVolume, d.tickingVolume)
        enableAppBlocking = v(.enableAppBlocking, d.enableAppBlocking)
        blockedAppBundleIDs = v(.blockedAppBundleIDs, d.blockedAppBundleIDs)
        enableWebBlocking = v(.enableWebBlocking, d.enableWebBlocking)
        webListType = v(.webListType, d.webListType)
        webEntries = v(.webEntries, d.webEntries)
        webBrowsers = v(.webBrowsers, d.webBrowsers)
        syncWithCalendar = v(.syncWithCalendar, d.syncWithCalendar)
        calendarIdentifier = v(.calendarIdentifier, d.calendarIdentifier)
        enableGlobalHotkeys = v(.enableGlobalHotkeys, d.enableGlobalHotkeys)
        hotkeys = v(.hotkeys, d.hotkeys)
    }
}

// MARK: - Tags

/// A name and a colour for grouping sessions. Durations live in presets (Presets.swift).
struct Tag: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var title: String
    var colorHex: String

    var color: Color { Color(hex: colorHex) }

    static let palette = ["9D5FFF", "3F7363", "D9534F", "F0AD4E", "5B8DEF", "9B59B6", "E67EA2", "2BB3A3", "8D6E63", "607D8B"]
    static let defaults = [
        Tag(title: "Work", colorHex: "5B8DEF"),
        Tag(title: "Personal", colorHex: "F0AD4E"),
        Tag(title: "Study", colorHex: "9B59B6"),
    ]
}

// MARK: - Session history

struct SessionRecord: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var phase: Phase
    /// nil for an untitled session and for breaks.
    var title: String?
    var tagID: UUID?
    var startedAt: Date
    var endedAt: Date
    var plannedSeconds: TimeInterval
    var focusedSeconds: TimeInterval
    var completed: Bool
    var interruptions: [Interruption] = []

    /// Wall-clock length including stops ("Duration With Interruptions").
    var durationWithInterruptions: TimeInterval { endedAt.timeIntervalSince(startedAt) }

    /// Name for lists: the title, else the tag's name (or "Session"), or the break's name.
    func label(tag: Tag?) -> String {
        if let t = normalizedTitle(title) { return t }
        return phase.isBreak ? phase.title : tag?.title ?? phase.title
    }
}

// MARK: - Persistence (JSON files in Application Support)

enum Store {
    static var directory: URL = {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("OpenDoro", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func load<T: Decodable>(_ name: String, as: T.Type) -> T? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(name + ".json")) else { return nil }
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        return try? dec.decode(T.self, from: data)
    }

    static func exists(_ name: String) -> Bool {
        FileManager.default.fileExists(atPath: directory.appendingPathComponent(name + ".json").path)
    }

    /// Whether anything besides settings was saved here. Older versions only wrote
    /// settings.json after a setting changed, so its absence alone doesn't mean a new install.
    static var hasSavedData: Bool { ["tags", "sessions", "state"].contains(where: exists) }

    static func save<T: Encodable>(_ value: T?, _ name: String) {
        let url = directory.appendingPathComponent(name + ".json")
        guard let value else { try? FileManager.default.removeItem(at: url); return }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(value) { try? data.write(to: url, options: .atomic) }
    }

    /// Copies every saved JSON file into `Backup-<timestamp>/` before a data upgrade.
    /// Returns false if any copy failed, so the caller can skip the upgrade and retry later.
    @discardableResult
    static func backUp(label: String, now: Date = Date()) -> Bool {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter({ $0.pathExtension == "json" }), !files.isEmpty else { return true }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd-HHmmss"
        let dir = directory.appendingPathComponent("Backup-\(f.string(from: now))-\(label)", isDirectory: true)
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            for file in files { try fm.copyItem(at: file, to: dir.appendingPathComponent(file.lastPathComponent)) }
            return true
        } catch {
            return false
        }
    }
}

// MARK: - Helpers

extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.trimmingCharacters(in: CharacterSet(charactersIn: "#"))).scanHexInt64(&v)
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

/// The app's colours, taken from its icon: a violet glass hourglass (#9D5FFF), fading to lavender
/// (#C4A4FA) where the light comes through, on a white tile.
///
/// Each colour meets WCAG 2.2 AA where it's used. Text needs 4.5:1 against its background, and a
/// button's white label 4.5:1 against the button. Shapes that carry meaning (the ring, a switch,
/// a bar in the chart) need 3:1. The brand violet itself is 3.8:1 on white, short for text, so text
/// and filled buttons use a deeper violet, and dark mode a lighter one for text.
enum Theme {
    /// The brand violet, exactly as in the icon. Graphics only, never text.
    static let brandNS = rgb(0x9D5FFF)

    /// Fills and tints: Start/Stop, switches, sliders, segmented controls, the ring, the cycle dots,
    /// chart bars. The violet of a filled macOS button, as in the reference: white labels on it
    /// read at 5.7:1 (light) and 4.5:1 (dark). Against the window: 5.7:1 on white, 3.7:1 on the
    /// dark window and 3.2:1 on a dark card.
    static let accentNS = dynamic(light: 0x7C3AED, dark: 0x8B52F7)
    static let accent = Color(nsColor: accentNS)

    /// Text and glyphs in the accent colour (links, the Statistics dates, icons on glass):
    /// The button violet in light mode, 5.7:1 on white (4.9:1 on a pop-up menu's grey), and a lighter
    /// violet in dark mode, 5.9:1 on the dark window and 4.9:1 on a card.
    static let accentText = Color(nsColor: dynamic(light: 0x7C3AED, dark: 0xB180FF))

    /// Breaks: orchid, the violet's neighbour, deep enough that a white label still reads on it
    /// (5.3:1 light, 4.8:1 dark) and the ring stands out from the window (5.3:1, 3.5:1).
    static let breakNS = dynamic(light: 0xAE12E2, dark: 0xB42DE1)
    static let breakTint = Color(nsColor: breakNS)

    /// Brighter versions for the screen-edge glow, which is light, not text: the brand violet
    /// when a session ends, and a light orchid when a break ends.
    static let accentGlowNS = rgb(0x9D5FFF)
    static let breakGlowNS = rgb(0xD48CF5)

    static func color(for p: Phase) -> Color { p.isBreak ? breakTint : accent }

    private static func rgb(_ hex: UInt32) -> NSColor {
        NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }

    /// A colour that follows the appearance: light and dark.
    private static func dynamic(light: UInt32, dark: UInt32) -> NSColor {
        NSColor(name: nil) { a in a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? rgb(dark) : rgb(light) }
    }
}

/// Local view state without `@State` (its macro plugin isn't in the Command Line Tools).
final class Local<T>: ObservableObject {
    @Published var value: T
    init(_ value: T) { self.value = value }
}

func formatTime(_ t: TimeInterval) -> String {
    let total = Int(t.rounded(.up))
    let h = total / 3600, m = (total % 3600) / 60, s = total % 60
    return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%02d:%02d", m, s)
}

func formatMinutes(_ s: TimeInterval) -> String {
    let m = Int(s / 60)
    return m >= 60 ? "\(m / 60) hr \(m % 60) min" : "\(m) min"
}

/// Original motivational lines for the completion notification.
enum Quotes {
    static let all = [
        "Small steps, taken daily, become big leaps.",
        "Focus is a muscle. You just trained it.",
        "Done is a feeling worth collecting.",
        "One clear block of time beats a scattered day.",
        "Rest well; the next session will thank you.",
        "Progress over perfection.",
        "Your attention is your most valuable resource.",
        "Deep work, then a deep breath.",
        "Momentum is built one session at a time.",
        "You showed up. That's the hard part.",
        "Quiet the noise, finish the thing.",
        "Consistency turns effort into results.",
    ]
    static func random() -> String { all.randomElement()! }
}
