import AppKit
import Carbon.HIToolbox
import EventKit
import ServiceManagement

// MARK: - Sounds

@MainActor
enum Sounds {
    /// macOS system alert sounds (Flow's own sound files are not reused).
    static let names: [String] = {
        let dir = URL(fileURLWithPath: "/System/Library/Sounds")
        let files = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        let n = files.filter { $0.hasSuffix(".aiff") }.map { String($0.dropLast(5)) }.sorted()
        return n.isEmpty ? ["Glass", "Hero", "Ping", "Purr", "Submarine", "Tink"] : n
    }()

    static func play(_ name: String, volume: Double) {
        guard name != "None", let s = NSSound(named: NSSound.Name(name))?.copy() as? NSSound else { return }
        s.volume = Float(volume)
        s.play()
    }

    private static var tickTimer: Timer?
    private static var tick: NSSound? = NSSound(data: makeTickWAV())
    private static var tock: NSSound? = NSSound(data: makeTickWAV(freq: 1200))
    private static var flip = false

    static func setTicking(_ on: Bool, volume: Double) {
        tick?.volume = Float(volume)
        tock?.volume = Float(volume)
        if on, tickTimer == nil {
            let t = Timer(timeInterval: 1, repeats: true) { _ in
                MainActor.assumeIsolated {
                    flip.toggle()
                    let s = flip ? tick : tock
                    s?.stop(); s?.play()
                }
            }
            RunLoop.main.add(t, forMode: .common)
            tickTimer = t
        } else if !on {
            tickTimer?.invalidate()
            tickTimer = nil
        }
    }

    /// A 25 ms decaying sine "tick", generated so no audio asset is needed.
    private static func makeTickWAV(freq: Double = 1500) -> Data {
        let rate = 44_100, n = rate * 25 / 1000
        var samples = [Int16](repeating: 0, count: n)
        for i in 0..<n {
            let t = Double(i) / Double(rate)
            let env = exp(-t * 220)
            samples[i] = Int16(max(-1, min(1, sin(2 * .pi * freq * t) * env)) * 26_000)
        }
        var d = Data()
        func u32(_ v: UInt32) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 4)) }
        func u16(_ v: UInt16) { var x = v.littleEndian; d.append(Data(bytes: &x, count: 2)) }
        d.append("RIFF".data(using: .ascii)!); u32(UInt32(36 + n * 2)); d.append("WAVE".data(using: .ascii)!)
        d.append("fmt ".data(using: .ascii)!); u32(16); u16(1); u16(1); u32(UInt32(rate)); u32(UInt32(rate * 2)); u16(2); u16(16)
        d.append("data".data(using: .ascii)!); u32(UInt32(n * 2))
        samples.withUnsafeBufferPointer { d.append(Data(buffer: $0)) }
        return d
    }
}

// MARK: - Calendar sync

@MainActor
final class CalendarSync {
    static let shared = CalendarSync()
    let store = EKEventStore()

    var hasAccess: Bool { EKEventStore.authorizationStatus(for: .event) == .fullAccess }

    func requestAccess(_ done: @escaping @MainActor (Bool) -> Void) {
        store.requestFullAccessToEvents { granted, _ in
            DispatchQueue.main.async { MainActor.assumeIsolated { done(granted) } }
        }
    }

    var calendars: [EKCalendar] {
        guard hasAccess else { return [] }
        return store.calendars(for: .event).filter(\.allowsContentModifications).sorted { $0.title < $1.title }
    }

    func add(_ r: SessionRecord, tag: Tag?, calendarID: String?) {
        guard hasAccess else { return }
        let cal = calendarID.flatMap { store.calendar(withIdentifier: $0) } ?? store.defaultCalendarForNewEvents
        guard let cal else { return }
        let e = EKEvent(eventStore: store)
        e.calendar = cal
        // "Title · Tag", or just one of them; "Session" when the session has neither.
        e.title = [normalizedTitle(r.title), tag?.title].compactMap { $0 }.joined(separator: " · ")
        if e.title.isEmpty { e.title = r.label(tag: nil) }
        e.startDate = r.startedAt
        e.endDate = r.endedAt
        e.notes = "Completed with OpenDoro · \(formatMinutes(r.focusedSeconds)) focused"
        try? store.save(e, span: .thisEvent)
    }
}

// MARK: - Launch at login

enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }
    @discardableResult
    static func set(_ on: Bool) -> String? {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            return nil
        } catch { return error.localizedDescription }
    }
}

// MARK: - Global hotkeys (Carbon; no Accessibility permission needed)

enum HotkeyAction: String, Codable, CaseIterable, Identifiable, CodingKeyRepresentable {
    case toggleTimer, skip, resetCycle, toggleWindow
    var id: String { rawValue }
    var title: String {
        switch self {
        case .toggleTimer: return "Start or stop timer"
        case .skip: return "Skip session or break"
        case .resetCycle: return "Reset cycle"
        case .toggleWindow: return "Show or hide window"
        }
    }
    var defaultCombo: KeyCombo {
        let m = UInt32(controlKey | optionKey)
        switch self {
        case .toggleTimer: return KeyCombo(keyCode: UInt32(kVK_ANSI_P), modifiers: m, key: "P")
        case .skip: return KeyCombo(keyCode: UInt32(kVK_ANSI_S), modifiers: m, key: "S")
        case .resetCycle: return KeyCombo(keyCode: UInt32(kVK_ANSI_R), modifiers: m, key: "R")
        case .toggleWindow: return KeyCombo(keyCode: UInt32(kVK_ANSI_F), modifiers: m, key: "F")
        }
    }
}

struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: UInt32
    var modifiers: UInt32
    var key: String

    var display: String {
        var s = ""
        if modifiers & UInt32(controlKey) != 0 { s += "⌃" }
        if modifiers & UInt32(optionKey) != 0 { s += "⌥" }
        if modifiers & UInt32(shiftKey) != 0 { s += "⇧" }
        if modifiers & UInt32(cmdKey) != 0 { s += "⌘" }
        return s + key
    }

    init(keyCode: UInt32, modifiers: UInt32, key: String) {
        self.keyCode = keyCode; self.modifiers = modifiers; self.key = key
    }

    /// From a key event; nil unless at least one of ⌘ ⌥ ⌃ is held.
    init?(event: NSEvent) {
        let f = event.modifierFlags
        var m: UInt32 = 0
        if f.contains(.command) { m |= UInt32(cmdKey) }
        if f.contains(.option) { m |= UInt32(optionKey) }
        if f.contains(.control) { m |= UInt32(controlKey) }
        if f.contains(.shift) { m |= UInt32(shiftKey) }
        guard m & UInt32(cmdKey | optionKey | controlKey) != 0 else { return nil }
        let special: [UInt16: String] = [49: "Space", 36: "↩", 51: "⌫", 53: "⎋", 123: "←", 124: "→", 125: "↓", 126: "↑"]
        let key = special[event.keyCode] ?? (event.charactersIgnoringModifiers ?? "?").uppercased()
        self.init(keyCode: UInt32(event.keyCode), modifiers: m, key: key)
    }
}

@MainActor
final class Hotkeys {
    static let shared = Hotkeys()
    private var refs: [EventHotKeyRef] = []
    private var handlerInstalled = false
    fileprivate static var actions: [UInt32: HotkeyAction] = [:]
    var perform: ((HotkeyAction) -> Void)?

    func apply(enabled: Bool, combos: [HotkeyAction: KeyCombo]) {
        refs.forEach { UnregisterEventHotKey($0) }
        refs.removeAll()
        Self.actions.removeAll()
        guard enabled else { return }
        installHandler()
        for (i, action) in HotkeyAction.allCases.enumerated() {
            let combo = combos[action] ?? action.defaultCombo
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x4F444F52), id: UInt32(i + 1)) // 'ODOR'
            if RegisterEventHotKey(combo.keyCode, combo.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref {
                refs.append(ref)
                Self.actions[UInt32(i + 1)] = action
            }
        }
    }

    private func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hk = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil,
                              MemoryLayout<EventHotKeyID>.size, nil, &hk)
            let id = hk.id
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    if let a = Hotkeys.actions[id] { Hotkeys.shared.perform?(a) }
                }
            }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
