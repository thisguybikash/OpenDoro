import AppKit
import Combine

enum TimerState: String { case pending, running, paused }

/// The app's single source of truth: cycle position, current session, settings, tags
/// and history. Completion uses one timer for the session's end; a 1 s tick only
/// refreshes the UI and menu bar.
@MainActor
final class TimerController: ObservableObject {
    static let shared = TimerController()

    @Published var settings: AppSettings { didSet { settingsChanged(from: oldValue) } }
    @Published var tags: [Tag] { didSet { Store.save(tags, "tags") } }
    @Published private(set) var records: [SessionRecord] { didSet { Store.save(records, "sessions") } }
    @Published private(set) var position = CyclePosition() { didSet { saveState() } }
    @Published private(set) var session: FocusSession? { didSet { saveState(); refreshEnforcement() } }
    @Published var title: String = "" { didSet { saveState() } }
    @Published private(set) var selectedTagID: UUID? { didSet { saveState() } }
    @Published private(set) var now = Date()
    @Published var lastError: String?

    let appBlocker = AppBlocker()
    let webBlocker = WebBlocker()

    // Window hooks (set by the app delegate).
    var onTimerStarted: (() -> Void)?
    var onBreakStarted: (() -> Void)?
    var onBreakEnded: (() -> Void)?
    var onAppearanceChanged: (() -> Void)?

    private var completionTimer: Timer?
    private var tick: Timer?
    private var saving = false

    private struct PersistedState: Codable {
        var position: CyclePosition
        var session: FocusSession?
        var title: String
        var tagID: UUID?
    }

    private init() {
        settings = Store.load("settings", as: AppSettings.self) ?? AppSettings()
        tags = Store.load("tags", as: [Tag].self) ?? Tag.defaults
        records = Store.load("sessions", as: [SessionRecord].self) ?? []
        if let s = Store.load("state", as: PersistedState.self) {
            position = s.position; session = s.session; title = s.title; selectedTagID = s.tagID
        }
        appBlocker.onBlocked = { [weak self] name in
            guard let self else { return }
            Toast.show(.init(title: "🔒 \(name) is blocked", message: "Blocked apps are unavailable during a Flow session.",
                             accent: .failure, actions: []), sound: nil)
        }
        webBlocker.onPermissionProblem = { [weak self] msg in
            self?.lastError = msg
            Toast.show(.init(title: "Website blocking needs permission",
                             message: "Allow OpenDoro to control your browser in System Settings → Privacy & Security → Automation.",
                             accent: .warning, actions: [.init(title: "Open Settings") {
                                 NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
                             }]), sound: nil, sticky: true)
        }
        Hotkeys.shared.perform = { [weak self] a in self?.perform(a) }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.now = Date() } }
        RunLoop.main.add(t, forMode: .common)
        tick = t
        Hotkeys.shared.apply(enabled: settings.enableGlobalHotkeys, combos: settings.hotkeys)
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.reconcile() }
        }
        reconcile()
        refreshEnforcement()
    }

    // MARK: Derived

    var durations: DurationConfig {
        if let t = selectedTag, t.usePreset { return t.preset }
        return settings.durations
    }
    var selectedTag: Tag? { tags.first { $0.id == selectedTagID } }
    var presetActive: Bool { selectedTag?.usePreset == true }
    var phase: Phase { session?.phase ?? position.phase(cycle: durations.cycle) }
    var state: TimerState {
        guard let s = session else { return .pending }
        return s.status == .running ? .running : .paused
    }
    /// Seconds per configured minute; only the snapshot test shortens it.
    var secondsPerMinute: Double = 60
    var plannedSeconds: TimeInterval { Double(durations.minutes(for: phase)) * secondsPerMinute }
    var remaining: TimeInterval { session?.remaining(at: now) ?? plannedSeconds }
    var progress: Double { session?.progress(at: now) ?? 0 }
    var cycleLength: Int { max(1, durations.cycle) }
    /// 1-based Flow number in the cycle.
    var cycleProgress: Int { min(cycleLength, position.flowIndex + 1) }
    var displayTitle: String {
        if phase.isBreak { return phase.title }
        let t = title.trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? "Flow" : t
    }
    var willCompleteAt: Date? { state == .running ? session?.effectiveEndAt : nil }

    /// Commitment Mode locks a running Flow.
    var isLocked: Bool { settings.enableCommitmentMode && phase == .flow && session != nil }
    var canStop: Bool { !(isLocked && state == .running) }
    var canSkip: Bool { !isLocked }
    var canRestartCycle: Bool { !isLocked && (position.step != 0 || session != nil) }
    var canNavigate: Bool { !settings.enableCommitmentMode }

    var completedFlowsToday: [SessionRecord] {
        records.filter { $0.phase == .flow && $0.completed && Calendar.current.isDateInToday($0.endedAt) }
    }

    // MARK: Commands

    func toggle() { state == .running ? stop() : start() }

    func start() {
        if let s = session {
            guard s.status == .paused else { return }
            let r = s.resumed()
            session = r
            schedule(r.remaining())
        } else {
            let s = FocusSession(phase: phase, duration: plannedSeconds)
            session = s
            schedule(s.remaining())
            if s.phase.isBreak { onBreakStarted?() }
        }
        onTimerStarted?()
    }

    /// Flow's "Stop" pauses and keeps the remaining time.
    func stop() {
        guard canStop, let s = session, s.status == .running else { return }
        completionTimer?.invalidate()
        session = s.paused()
    }

    /// Skip: a break ends and the next Flow starts; a Flow moves on to its break.
    func skip() {
        guard canSkip else { return }
        let wasBreak = phase.isBreak
        endSession(completed: false)
        advance()
        if wasBreak { onBreakEnded?(); start() } else if durations.startBreakAutomatically { start() }
    }

    func next() {
        guard canNavigate else { return }
        endSession(completed: false)
        if phase.isBreak { onBreakEnded?() }
        advance()
    }

    func previous() {
        guard canNavigate else { return }
        let hadSession = session != nil
        endSession(completed: false)
        if phase.isBreak { onBreakEnded?() }
        // Restart the current session if it had started, else step back.
        if !hadSession { position = position.previous(cycle: cycleLength) }
    }

    func restartCycle() {
        guard !isLocked else { return }
        endSession(completed: false)
        onBreakEnded?()
        position = CyclePosition()
    }

    func setDuration(minutes: Int, for p: Phase) {
        if presetActive, let i = tags.firstIndex(where: { $0.id == selectedTagID }) {
            tags[i].preset.set(minutes, for: p)
        } else {
            settings.durations.set(minutes, for: p)
        }
        applyDurationToCurrent()
    }

    func setCycle(_ n: Int) {
        let v = min(10, max(1, n))
        if presetActive, let i = tags.firstIndex(where: { $0.id == selectedTagID }) { tags[i].preset.cycle = v }
        else { settings.durations.cycle = v }
        if position.step >= CyclePosition.steps(cycle: v) { position = CyclePosition() }
    }

    func selectTag(_ id: UUID?) {
        selectedTagID = id
        if session == nil, position.step >= CyclePosition.steps(cycle: cycleLength) { position = CyclePosition() }
        applyDurationToCurrent()
    }

    func perform(_ a: HotkeyAction) {
        switch a {
        case .toggleTimer: toggle()
        case .skip: skip()
        case .resetCycle: restartCycle()
        case .toggleWindow: WindowManager.shared.toggleMainWindow()
        }
    }

    // MARK: History

    func addRecord(_ r: SessionRecord) { records.append(r); records.sort { $0.startedAt < $1.startedAt } }
    func updateRecord(_ r: SessionRecord) { if let i = records.firstIndex(where: { $0.id == r.id }) { records[i] = r } }
    func deleteRecord(_ id: UUID) { records.removeAll { $0.id == id } }
    func resetStatistics() { records.removeAll() }

    func deleteTag(_ id: UUID) {
        tags.removeAll { $0.id == id }
        if selectedTagID == id { selectTag(nil) }
        records = records.map { var r = $0; if r.tagID == id { r.tagID = nil }; return r }
    }

    // MARK: Internals

    private func advance() { position = position.next(cycle: cycleLength) }

    private func applyDurationToCurrent() {
        guard let s = session, s.phase == phase else { return }
        if let u = s.withDuration(plannedSeconds) {
            session = u
            if u.status == .running { schedule(u.remaining()) }
        }
    }

    /// Records the current session (if it was started) and clears it.
    private func endSession(completed: Bool, at end: Date = Date()) {
        completionTimer?.invalidate()
        guard var s = session else { return }
        if s.status == .paused { s = s.resumed(at: end) } // close the open interruption
        let focused = completed ? s.totalDuration : s.elapsed(at: end)
        session = nil
        guard focused >= 1 || completed else { return }
        let rec = SessionRecord(phase: s.phase, title: s.phase == .flow ? displayTitle : s.phase.title, tagID: selectedTagID,
                                startedAt: s.startedAt, endedAt: completed ? min(end, s.effectiveEndAt) : end,
                                plannedSeconds: s.totalDuration, focusedSeconds: focused,
                                completed: completed, interruptions: s.interruptions)
        records.append(rec)
        if completed, rec.phase == .flow, settings.syncWithCalendar {
            CalendarSync.shared.add(rec, tag: selectedTag, calendarID: settings.calendarIdentifier)
        }
    }

    private func complete() {
        let finished = phase
        endSession(completed: true)
        advance()
        let nextPhase = phase
        if finished == .flow {
            notify(title: "Flow completed.", body: settings.showMotivationalQuotes ? Quotes.random() : "Take a break.",
                   sound: settings.flowCompleteSound, next: nextPhase)
            if durations.startBreakAutomatically { start() }
        } else {
            onBreakEnded?()
            notify(title: "Break completed.", body: "Let's focus.", sound: settings.breakCompleteSound, next: nextPhase)
            if durations.startFlowAutomatically { start() }
        }
    }

    private func notify(title: String, body: String, sound: String, next: Phase) {
        Sounds.play(sound, volume: settings.notificationsVolume)
        if settings.glowScreenEdgesOnCompletion {
            ScreenGlow.flash(color: next.isBreak ? Theme.accentGlowNS : Theme.breakNS)
        }
        guard settings.allowNotifications else { return }
        var actions: [Toast.Action] = []
        if session == nil {
            actions.append(.init(title: "Start") { [weak self] in self?.start() })
            if next.isBreak { actions.append(.init(title: "Skip") { [weak self] in self?.skip() }) }
        } else if next.isBreak, canSkip {
            actions.append(.init(title: "Skip") { [weak self] in self?.skip() })
        }
        Toast.show(.init(title: title, message: body, accent: .success, actions: actions), sound: nil, sticky: session == nil)
    }

    private func schedule(_ seconds: TimeInterval) {
        completionTimer?.invalidate()
        let t = Timer(timeInterval: max(0, seconds), repeats: false) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let s = self.session, s.status == .running else { return }
                if s.remaining() > 0.25 { self.schedule(s.remaining()) } else { self.complete() }
            }
        }
        t.tolerance = 0.1
        RunLoop.main.add(t, forMode: .common)
        completionTimer = t
    }

    /// After wake or relaunch: finish an expired session or re-arm the timer.
    func reconcile() {
        guard let s = session, s.status == .running else { return }
        if s.remaining() <= 0 { complete() } else { schedule(s.remaining()) }
    }

    private func refreshEnforcement() {
        let flowRunning = session?.phase == .flow && session?.status == .running
        if flowRunning, settings.enableAppBlocking { appBlocker.activate(bundleIDs: settings.blockedAppBundleIDs) }
        else { appBlocker.deactivate() }
        if flowRunning, settings.enableWebBlocking {
            webBlocker.activate(entries: settings.webEntries, listType: settings.webListType, browserIDs: settings.webBrowsers)
        } else { webBlocker.deactivate() }
        Sounds.setTicking(flowRunning && settings.enableTickingSound, volume: settings.tickingVolume)
    }

    private func settingsChanged(from old: AppSettings) {
        Store.save(settings, "settings")
        if old.enableGlobalHotkeys != settings.enableGlobalHotkeys || old.hotkeys != settings.hotkeys {
            Hotkeys.shared.apply(enabled: settings.enableGlobalHotkeys, combos: settings.hotkeys)
        }
        if old.launchAtLogin != settings.launchAtLogin, let err = LaunchAtLogin.set(settings.launchAtLogin) {
            lastError = "Launch at Login: \(err)"
        }
        if old.appearance != settings.appearance || old.keepWindowOnTop != settings.keepWindowOnTop { onAppearanceChanged?() }
        if old.durations != settings.durations, !presetActive { applyDurationToCurrent() }
        refreshEnforcement()
    }

    private func saveState() {
        Store.save(PersistedState(position: position, session: session, title: title, tagID: selectedTagID), "state")
    }

    /// Launch behaviours from Flow's "Launch" settings.
    func applyLaunchSettings() {
        if settings.resetCycleAtLaunch, session == nil { position = CyclePosition() }
        if settings.startTimerAtLaunch, state != .running { start() }
    }
}
