import AppKit
import Combine

enum TimerState: String { case pending, running, paused }

/// The timer's saved state (state.json).
struct PersistedState: Codable {
    var position = CyclePosition()
    var session: FocusSession?
    var setup = SessionSetup()
}

extension PersistedState {
    /// Before data version 3 the title and tag were saved on their own.
    private enum LegacyKeys: String, CodingKey { case title, tagID }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        position = (try? c.decodeIfPresent(CyclePosition.self, forKey: .position)) ?? CyclePosition()
        session = try? c.decodeIfPresent(FocusSession.self, forKey: .session)
        if let s = try? c.decodeIfPresent(SessionSetup.self, forKey: .setup) {
            setup = s
        } else {
            let old = try decoder.container(keyedBy: LegacyKeys.self)
            setup = SessionSetup(title: try? old.decodeIfPresent(String.self, forKey: .title),
                                 tagID: try? old.decodeIfPresent(UUID.self, forKey: .tagID))
        }
    }
}

/// The app's single source of truth: cycle position, current session and its setup,
/// settings, tags, presets and history. Completion uses one timer for the session's end; a 1 s tick only
/// refreshes the UI and menu bar.
@MainActor
final class TimerController: ObservableObject {
    static let shared = TimerController()

    @Published var settings: AppSettings { didSet { settingsChanged(from: oldValue) } }
    @Published var tags: [Tag] { didSet { Store.save(tags, "tags") } }
    /// Pinned presets and recents (see Presets.swift).
    @Published private(set) var presets: [Preset] { didSet { Store.save(presets, "presets") } }
    @Published private(set) var records: [SessionRecord] { didSet { Store.save(records, "sessions") } }
    @Published private(set) var position = CyclePosition() { didSet { saveState() } }
    /// `now` catches up whenever the session changes, so a session that has just started
    /// or resumed shows its own time (25:00), not a second more from the last tick.
    @Published private(set) var session: FocusSession? { didSet { now = Date(); saveState(); refreshEnforcement() } }
    /// Title, tag and preset of the current (or next) session.
    @Published private(set) var setup = SessionSetup() { didSet { saveState() } }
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

    private init() {
        // Data from an older version is backed up, upgraded (see Migration) and rewritten
        // in the current format. If the backup fails, the upgrade still applies for this
        // launch but nothing is rewritten, and it runs again at the next launch.
        let saved = Store.load("settings", as: AppSettings.self)
        let version = saved?.schemaVersion ?? (Store.hasSavedData ? 1 : AppSettings.currentSchemaVersion)
        let upgrading = version < AppSettings.currentSchemaVersion
        let backedUp = upgrading && Store.backUp(label: "v\(version)")
        var loadedSettings = saved ?? AppSettings()
        loadedSettings.schemaVersion = upgrading && !backedUp ? version : AppSettings.currentSchemaVersion
        settings = loadedSettings
        tags = Store.load("tags", as: [Tag].self) ?? Tag.defaults
        var loadedPresets = Store.load("presets", as: [Preset].self) ?? []
        var loadedRecords = Store.load("sessions", as: [SessionRecord].self) ?? []
        var state = Store.load("state", as: PersistedState.self)
        if upgrading {
            let legacyTags = Store.load("tags", as: [Migration.LegacyTag].self) ?? []
            loadedPresets = Migration.presets(from: legacyTags, existing: loadedPresets, now: Date())
            loadedRecords = Migration.records(loadedRecords)
            if let s = state { state?.setup = Migration.setup(s.setup, legacyTags: legacyTags) }
        }
        presets = loadedPresets
        records = loadedRecords
        if let s = state { position = s.position; session = s.session; setup = s.setup }
        // The default tags get new ids at every launch until they're saved, which would
        // cut sessions and presets off from their tag.
        if !Store.exists("tags") { Store.save(tags, "tags") }
        // A new install records its data version straight away.
        if backedUp || (saved == nil && !upgrading) { Store.save(settings, "settings") }
        if backedUp {
            Store.save(tags, "tags")
            Store.save(presets, "presets")
            Store.save(records, "sessions")
            saveState()
        }
        appBlocker.onBlocked = { [weak self] name in
            guard let self else { return }
            Toast.show(.init(title: "🔒 \(name) is blocked", message: "Blocked apps are unavailable during a session.",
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

    /// The active preset's durations, else the defaults.
    var durations: DurationConfig { activePreset?.durations ?? settings.durations }
    var selectedTagID: UUID? { setup.tagID }
    var selectedTag: Tag? { tags.first { $0.id == setup.tagID } }
    /// The preset or recent in use, if any.
    var activePreset: Preset? { presets.preset(setup.presetID) }
    var presetActive: Bool { activePreset != nil }
    var pinnedPresets: [Preset] { presets.pinned }
    var recentPresets: [Preset] { presets.recents }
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
    /// 1-based session number in the cycle.
    var cycleProgress: Int { min(cycleLength, position.focusIndex + 1) }
    /// What the timer is for: the title, else the tag's name, else "Session". A break shows its own name.
    var label: String {
        if phase.isBreak { return phase.title }
        return setup.cleanTitle ?? selectedTag?.title ?? Phase.focus.title
    }
    var willCompleteAt: Date? { state == .running ? session?.effectiveEndAt : nil }

    /// Commitment Mode locks a session in progress.
    var isLocked: Bool { settings.enableCommitmentMode && phase == .focus && session != nil }
    var canStop: Bool { !(isLocked && state == .running) }
    var canSkip: Bool { !isLocked }
    var canRestartCycle: Bool { !isLocked && (position.step != 0 || session != nil) }
    var canNavigate: Bool { !settings.enableCommitmentMode }

    var completedSessionsToday: [SessionRecord] {
        records.filter { $0.phase == .focus && $0.completed && Calendar.current.isDateInToday($0.endedAt) }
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

    /// Skip: a break ends and the next session starts; a session moves on to its break.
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

    /// Changes the durations in use: the active preset's, else the defaults.
    func editDurations(_ change: (inout DurationConfig) -> Void) {
        if let i = presets.firstIndex(where: { $0.id == setup.presetID }) {
            change(&presets[i].durations)
        } else {
            change(&settings.durations)
        }
        keepPositionInCycle()
        applyDurationToCurrent()
    }

    func setDuration(minutes: Int, for p: Phase) { editDurations { $0.set(minutes, for: p) } }

    func setCycle(_ n: Int) { editDurations { $0.cycle = min(10, max(1, n)) } }

    // MARK: Setup: title, tag and preset

    /// Sets the title of the current session. A preset in use keeps its own title.
    func setTitle(_ t: String?) {
        setup.title = (t ?? "").isEmpty ? nil : t
    }

    /// Uses just a tag, with the default durations. A title set by hand stays; a preset's
    /// title leaves with the preset.
    func selectTag(_ id: UUID?) {
        guard !isLocked else { return }
        setup = SessionSetup(title: setup.presetID == nil ? setup.title : nil, tagID: id, presetID: nil)
        keepPositionInCycle()
        applyDurationToCurrent()
    }

    /// Switches to a preset or recent without starting it. The cycle position stays
    /// unless the preset's cycle is shorter.
    func selectPreset(_ id: UUID) {
        guard !isLocked, let p = presets.preset(id) else { return }
        setup = SessionSetup(title: p.title, tagID: p.tagID, presetID: p.id)
        keepPositionInCycle()
        applyDurationToCurrent()
    }

    /// From the session menu: starts a preset or recent when the timer is idle, or
    /// switches the session in progress to it (nothing is lost either way).
    func choosePreset(_ id: UUID) {
        if session == nil { startPreset(id) } else { selectPreset(id) }
    }

    /// Starts a preset or recent at the beginning of its cycle. A session in progress
    /// ends first and is recorded as incomplete.
    @discardableResult
    func startPreset(_ id: UUID) -> Bool {
        guard !isLocked, let p = presets.preset(id) else { return false }
        endForNewStart()
        presets.touch(id, now: Date())
        begin(SessionSetup(title: p.title, tagID: p.tagID, presetID: p.id))
        return true
    }

    /// Starts a new session, like a new timer in Clock. With a title or custom durations
    /// it's remembered in Recents; `saveAsPreset` keeps it as a preset. A session in
    /// progress ends first and is recorded as incomplete.
    @discardableResult
    func startNew(title: String?, tagID: UUID?, durations: DurationConfig, saveAsPreset: Bool = false) -> Bool {
        guard !isLocked else { return false }
        endForNewStart()
        let t = normalizedTitle(title)
        var presetID: UUID?
        if saveAsPreset || t != nil || durations != settings.durations {
            presetID = presets.remember(title: t, tagID: tagID, durations: durations, pin: saveAsPreset, now: Date())
        }
        begin(SessionSetup(title: t, tagID: tagID, presetID: presetID))
        return true
    }

    /// Adds a preset with the default durations at the end of the list (Settings → Presets).
    @discardableResult
    func addPreset() -> UUID {
        presets.addPinned(title: "New Preset", tagID: nil, durations: settings.durations, now: Date())
    }

    func pinPreset(_ id: UUID) { presets.setPinned(id, true, now: Date(), keeping: setup.presetID) }
    func unpinPreset(_ id: UUID) { presets.setPinned(id, false, now: Date(), keeping: setup.presetID) }
    func movePreset(_ id: UUID, by delta: Int) { presets.movePinned(id, by: delta) }

    /// Saves changes to a preset. If it's in use, its title, tag and durations apply now.
    func updatePreset(_ p: Preset) {
        guard let i = presets.firstIndex(where: { $0.id == p.id }) else { return }
        presets[i] = p
        guard setup.presetID == p.id else { return }
        setup.title = p.title
        setup.tagID = p.tagID
        keepPositionInCycle()
        applyDurationToCurrent()
    }

    /// Deletes a preset. If it's in use, the session keeps its title and tag and goes
    /// back to the default durations.
    func deletePreset(_ id: UUID) {
        presets.removeAll { $0.id == id }
        guard setup.presetID == id else { return }
        setup.presetID = nil
        keepPositionInCycle()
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
        if setup.tagID == id { setup.tagID = nil }
        presets = presets.map { var p = $0; if p.tagID == id { p.tagID = nil }; return p }
        records = records.map { var r = $0; if r.tagID == id { r.tagID = nil }; return r }
    }

    // MARK: Internals

    private func advance() { position = position.next(cycle: cycleLength) }

    /// Back to the first session if the cycle got shorter than the current position.
    private func keepPositionInCycle() {
        if position.step >= CyclePosition.steps(cycle: cycleLength) { position = CyclePosition() }
    }

    /// Before starting something new: records a session in progress as incomplete.
    private func endForNewStart() {
        endSession(completed: false)
        onBreakEnded?()
    }

    /// Switches to `new` and starts the first session of its cycle.
    private func begin(_ new: SessionSetup) {
        setup = new
        position = CyclePosition()
        start()
    }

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
        let rec = SessionRecord(phase: s.phase, title: s.phase == .focus ? setup.cleanTitle : nil, tagID: setup.tagID,
                                startedAt: s.startedAt, endedAt: completed ? min(end, s.effectiveEndAt) : end,
                                plannedSeconds: s.totalDuration, focusedSeconds: focused,
                                completed: completed, interruptions: s.interruptions)
        records.append(rec)
        if completed, rec.phase == .focus, settings.syncWithCalendar {
            CalendarSync.shared.add(rec, tag: selectedTag, calendarID: settings.calendarIdentifier)
        }
    }

    private func complete() {
        let finished = phase
        endSession(completed: true)
        advance()
        let nextPhase = phase
        if finished == .focus {
            notify(title: "Session completed.", body: settings.showMotivationalQuotes ? Quotes.random() : "Take a break.",
                   sound: settings.sessionCompleteSound, next: nextPhase)
            if durations.startBreakAutomatically { start() }
        } else {
            onBreakEnded?()
            notify(title: "Break completed.", body: "Let's focus.", sound: settings.breakCompleteSound, next: nextPhase)
            if durations.startSessionsAutomatically { start() }
        }
    }

    private func notify(title: String, body: String, sound: String, next: Phase) {
        Sounds.play(sound, volume: settings.notificationsVolume)
        if settings.glowScreenEdgesOnCompletion {
            ScreenGlow.flash(color: next.isBreak ? Theme.accentGlowNS : Theme.breakGlowNS)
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
        let focusRunning = session?.phase == .focus && session?.status == .running
        if focusRunning, settings.enableAppBlocking { appBlocker.activate(bundleIDs: settings.blockedAppBundleIDs) }
        else { appBlocker.deactivate() }
        if focusRunning, settings.enableWebBlocking {
            webBlocker.activate(entries: settings.webEntries, listType: settings.webListType, browserIDs: settings.webBrowsers)
        } else { webBlocker.deactivate() }
        Sounds.setTicking(focusRunning && settings.enableTickingSound, volume: settings.tickingVolume)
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
        Store.save(PersistedState(position: position, session: session, setup: setup), "state")
    }

    /// Launch behaviours from Flow's "Launch" settings.
    func applyLaunchSettings() {
        if settings.resetCycleAtLaunch, session == nil { position = CyclePosition() }
        if settings.startTimerAtLaunch, state != .running { start() }
    }
}
