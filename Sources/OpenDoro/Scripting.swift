import AppKit

// AppleScript commands declared in Resources/OpenDoro.sdef. Cocoa scripting runs them
// on the main thread.

class ODCommand: NSScriptCommand {
    override func performDefaultImplementation() -> Any? {
        MainActor.assumeIsolated { run(TimerController.shared) }
    }
    @MainActor func run(_ c: TimerController) -> Any? { nil }
}

@objc(ODStartCommand) final class ODStartCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.start(); return nil } }
@objc(ODStopCommand) final class ODStopCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.stop(); return nil } }
@objc(ODSkipCommand) final class ODSkipCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.skip(); return nil } }
@objc(ODPreviousCommand) final class ODPreviousCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.previous(); return nil } }
@objc(ODResetCommand) final class ODResetCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.restartCycle(); return nil } }
@objc(ODShowCommand) final class ODShowCommand: ODCommand { override func run(_ c: TimerController) -> Any? { WindowManager.shared.showMainWindow(); return nil } }
@objc(ODHideCommand) final class ODHideCommand: ODCommand { override func run(_ c: TimerController) -> Any? { WindowManager.shared.hideMainWindow(); return nil } }
@objc(ODGetPhaseCommand) final class ODGetPhaseCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.phase.title.lowercased() } }
@objc(ODGetStateCommand) final class ODGetStateCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.state.rawValue } }
@objc(ODGetTimeCommand) final class ODGetTimeCommand: ODCommand { override func run(_ c: TimerController) -> Any? { formatTime(c.remaining) } }
@objc(ODGetTimerStatusCommand) final class ODGetTimerStatusCommand: ODCommand {
    override func run(_ c: TimerController) -> Any? { Automation.status(c) }
}
@objc(ODSetTitleCommand) final class ODSetTitleCommand: ODCommand {
    override func run(_ c: TimerController) -> Any? { c.setTitle(directParameter as? String); return nil }
}
@objc(ODGetTitleCommand) final class ODGetTitleCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.label } }
@objc(ODSetDurationCommand) final class ODSetDurationCommand: ODCommand {
    override func run(_ c: TimerController) -> Any? {
        let minutes = (directParameter as? NSNumber)?.intValue ?? c.durations.minutes(for: c.phase)
        let phase = (evaluatedArguments?["phase"] as? String).flatMap(Automation.phase) ?? c.phase
        c.setDuration(minutes: minutes, for: phase)
        return nil
    }
}
@objc(ODGetDurationCommand) final class ODGetDurationCommand: ODCommand {
    override func run(_ c: TimerController) -> Any? { c.durations.minutes(for: c.phase) }
}
@objc(ODSetTagCommand) final class ODSetTagCommand: ODCommand {
    override func run(_ c: TimerController) -> Any? { Automation.setTag(c, directParameter as? String); return nil }
}
@objc(ODGetTagCommand) final class ODGetTagCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.selectedTag?.title ?? "" } }
@objc(ODGetAllTagsCommand) final class ODGetAllTagsCommand: ODCommand { override func run(_ c: TimerController) -> Any? { c.tags.map(\.title) } }
@objc(ODStartPresetCommand) final class ODStartPresetCommand: ODCommand {
    override func run(_ c: TimerController) -> Any? {
        if let e = Automation.startPreset(c, directParameter as? String) {
            scriptErrorNumber = e.code
            scriptErrorString = e.message
        }
        return nil
    }
}
@objc(ODGetAllPresetsCommand) final class ODGetAllPresetsCommand: ODCommand {
    override func run(_ c: TimerController) -> Any? { c.pinnedPresets.map { $0.name(tags: c.tags) } }
}

@MainActor
enum Automation {
    static func phase(_ s: String) -> Phase? {
        switch s.lowercased().replacingOccurrences(of: "_", with: " ") {
        case "session", "focus", "flow", "work": return .focus
        case "short break", "shortbreak", "short": return .shortBreak
        case "long break", "longbreak", "long": return .longBreak
        default: return nil
        }
    }

    static func status(_ c: TimerController) -> String {
        "\(c.phase.title) · \(c.state.rawValue) · \(formatTime(c.remaining)) · \(c.cycleProgress)/\(c.cycleLength)"
    }

    /// A preset, then a recent, whose name (as the session menu shows it) matches, ignoring case.
    static func preset(_ c: TimerController, named name: String?) -> Preset? {
        let n = (name ?? "").trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return nil }
        let matches = { (p: Preset) in p.name(tags: c.tags).caseInsensitiveCompare(n) == .orderedSame }
        return c.pinnedPresets.first(where: matches) ?? c.recentPresets.first(where: matches)
    }

    /// Starts a preset by name. If the timer already uses it, it just runs. Otherwise a session
    /// in progress ends first (recorded as incomplete), as with New Session. Returns an
    /// AppleScript error number and message when it can't.
    static func startPreset(_ c: TimerController, _ name: String?) -> (code: Int, message: String)? {
        guard let p = preset(c, named: name) else {
            return (-1728, "There's no preset named “\(name ?? "")”.")   // errAENoSuchObject
        }
        if c.setup.presetID == p.id {
            if c.state != .running { c.start() }
            return nil
        }
        guard c.startPreset(p.id) else {
            return (-10000, "Commitment Mode is on, so the session in progress can't be replaced.")   // errAEEventFailed
        }
        return nil
    }

    static func setTag(_ c: TimerController, _ title: String?) {
        let t = (title ?? "").trimmingCharacters(in: .whitespaces)
        c.selectTag(t.isEmpty ? nil : c.tags.first { $0.title.caseInsensitiveCompare(t) == .orderedSame }?.id)
    }

    /// opendoro://start|stop|toggle|skip|previous|reset|show|hide|title?text=…|tag?name=…|preset?name=…|duration?minutes=…&phase=…
    static func handle(_ url: URL) {
        guard url.scheme == "opendoro" else { return }
        let c = TimerController.shared
        let q = Dictionary(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.map { ($0.name, $0.value ?? "") } ?? [],
                           uniquingKeysWith: { $1 })
        switch (url.host ?? "").lowercased() {
        case "start": c.start()
        case "stop": c.stop()
        case "toggle": c.toggle()
        case "skip": c.skip()
        case "previous": c.previous()
        case "next": c.next()
        case "reset": c.restartCycle()
        case "show": WindowManager.shared.showMainWindow()
        case "hide": WindowManager.shared.hideMainWindow()
        case "mini": WindowManager.shared.showMiniWindow()
        case "statistics": WindowManager.shared.showStatistics()
        case "settings": WindowManager.shared.showSettings()
        case "title": c.setTitle(q["text"])
        case "tag": setTag(c, q["name"])
        case "preset": _ = startPreset(c, q["name"])
        case "duration":
            if let m = Int(q["minutes"] ?? "") { c.setDuration(minutes: m, for: q["phase"].flatMap(phase) ?? c.phase) }
        default: break
        }
    }
}
