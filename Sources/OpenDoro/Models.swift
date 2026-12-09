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
    var flowMinutes: Int = 25
    var shortBreakMinutes: Int = 5
    var longBreakMinutes: Int = 30
    var cycle: Int = 4
    var startBreakAutomatically = false
    var startFlowAutomatically = false

    func minutes(for p: Phase) -> Int {
        switch p {
        case .flow: return flowMinutes
        case .shortBreak: return shortBreakMinutes
        case .longBreak: return longBreakMinutes
        }
    }
    mutating func set(_ m: Int, for p: Phase) {
        let v = min(90, max(1, m))
        switch p {
        case .flow: flowMinutes = v
        case .shortBreak: shortBreakMinutes = v
        case .longBreak: longBreakMinutes = v
        }
    }

    static let presetMinutes: [Phase: [Int]] = [
        .flow: [15, 20, 25, 30, 45, 50, 60, 90],
        .shortBreak: [5, 10],
        .longBreak: [15, 20, 30],
    ]
}

struct AppSettings: Codable, Equatable {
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
    var openStatisticsAsSeparateWindow = false
    var keepWindowOnTop = false
    // Menu bar
    var menuBarIconStyle: MenuBarIconStyle = .pill
    var menuBarPillMigrated = true
    var coloredMenuBarIcon = true
    var titleInMenuBarIcon = false
    // Notifications and sound
    var allowNotifications = true
    var flowCompleteSound = "Glass"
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
        let d = AppSettings()
        func v<T: Decodable>(_ k: CodingKeys, _ def: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? def }
        durations = v(.durations, d.durations)
        enableCommitmentMode = v(.enableCommitmentMode, d.enableCommitmentMode)
        launchAtLogin = v(.launchAtLogin, d.launchAtLogin)
        showWindowAtLaunch = v(.showWindowAtLaunch, d.showWindowAtLaunch)
        resetCycleAtLaunch = v(.resetCycleAtLaunch, d.resetCycleAtLaunch)
        startTimerAtLaunch = v(.startTimerAtLaunch, d.startTimerAtLaunch)
        appearance = v(.appearance, d.appearance)
        fullscreenAtStartOfBreak = v(.fullscreenAtStartOfBreak, d.fullscreenAtStartOfBreak)
        hideWindowOnTimerStart = v(.hideWindowOnTimerStart, d.hideWindowOnTimerStart)
        openStatisticsAsSeparateWindow = v(.openStatisticsAsSeparateWindow, d.openStatisticsAsSeparateWindow)
        keepWindowOnTop = v(.keepWindowOnTop, d.keepWindowOnTop)
        menuBarIconStyle = v(.menuBarIconStyle, d.menuBarIconStyle)
        // One-time switch to the new pill timer for settings saved before it existed.
        menuBarPillMigrated = v(.menuBarPillMigrated, false)
        if !menuBarPillMigrated { menuBarIconStyle = .pill; menuBarPillMigrated = true }
        glowScreenEdgesOnCompletion = v(.glowScreenEdgesOnCompletion, d.glowScreenEdgesOnCompletion)
        coloredMenuBarIcon = v(.coloredMenuBarIcon, d.coloredMenuBarIcon)
        titleInMenuBarIcon = v(.titleInMenuBarIcon, d.titleInMenuBarIcon)
        allowNotifications = v(.allowNotifications, d.allowNotifications)
        flowCompleteSound = v(.flowCompleteSound, d.flowCompleteSound)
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

// MARK: - Tags and presets

struct Tag: Codable, Identifiable, Equatable, Hashable {
    var id = UUID()
    var title: String
    var colorHex: String
    var usePreset = false
    var preset = DurationConfig()

    var color: Color { Color(hex: colorHex) }

    static let palette = ["3F7363", "D9534F", "F0AD4E", "5B8DEF", "9B59B6", "E67EA2", "2BB3A3", "8D6E63", "607D8B"]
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
    var title: String
    var tagID: UUID?
    var startedAt: Date
    var endedAt: Date
    var plannedSeconds: TimeInterval
    var focusedSeconds: TimeInterval
    var completed: Bool
    var interruptions: [Interruption] = []

    /// Wall-clock length including stops ("Duration With Interruptions").
    var durationWithInterruptions: TimeInterval { endedAt.timeIntervalSince(startedAt) }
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

    static func save<T: Encodable>(_ value: T?, _ name: String) {
        let url = directory.appendingPathComponent(name + ".json")
        guard let value else { try? FileManager.default.removeItem(at: url); return }
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        if let data = try? enc.encode(value) { try? data.write(to: url, options: .atomic) }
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

enum Theme {
    /// Flow-style deep green and its break tint.
    static let accent = Color(hex: "3F7363")
    static let accentNS = NSColor(red: 0x3F / 255, green: 0x73 / 255, blue: 0x63 / 255, alpha: 1)
    static let breakTint = Color(hex: "5FA88E")
    static let breakNS = NSColor(red: 0x5F / 255, green: 0xA8 / 255, blue: 0x8E / 255, alpha: 1)
    /// Brighter green for the completion glow (the brand green is too dark at screen edges).
    static let accentGlowNS = NSColor(red: 0x4C / 255, green: 0xC2 / 255, blue: 0x8F / 255, alpha: 1)
    static func color(for p: Phase) -> Color { p.isBreak ? breakTint : accent }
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
        "Rest well; the next Flow will thank you.",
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
