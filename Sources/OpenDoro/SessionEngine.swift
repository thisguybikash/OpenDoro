import Foundation

enum Phase: String, Codable, CaseIterable, Identifiable {
    case focus, shortBreak, longBreak
    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus: return "Session"
        case .shortBreak: return "Break"   // as in Flow: a break, or a long break
        case .longBreak: return "Long Break"
        }
    }

    var isBreak: Bool { self != .focus }

    /// Reads data saved before the rename, when the focus phase was stored as "flow".
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        if raw == "flow" { self = .focus; return }
        guard let p = Phase(rawValue: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown phase \(raw)"))
        }
        self = p
    }
}

enum SessionStatus: String, Codable { case running, paused }

/// A timed session. Time remaining is derived from `effectiveEndAt` while running and
/// frozen in `remainingAtPause` while stopped, so stopped time never counts and one
/// completion timer is enough. (Model taken from Raycast Focus' backend.)
struct FocusSession: Codable, Equatable {
    static let maxDuration: TimeInterval = 24 * 60 * 60

    var id = UUID()
    var phase: Phase
    var status: SessionStatus = .running
    var startedAt: Date
    var targetEndAt: Date
    var effectiveEndAt: Date
    var remainingAtPause: TimeInterval?
    var pausedAt: Date?
    var interruptions: [Interruption] = []

    init(phase: Phase, duration: TimeInterval, now: Date = Date()) {
        let d = min(max(1, duration), Self.maxDuration)
        self.phase = phase
        self.startedAt = now
        self.targetEndAt = now.addingTimeInterval(d)
        self.effectiveEndAt = self.targetEndAt
    }

    var totalDuration: TimeInterval { targetEndAt.timeIntervalSince(startedAt) }

    func remaining(at now: Date = Date()) -> TimeInterval {
        switch status {
        case .paused: return max(0, remainingAtPause ?? effectiveEndAt.timeIntervalSince(now))
        case .running: return max(0, effectiveEndAt.timeIntervalSince(now))
        }
    }

    func elapsed(at now: Date = Date()) -> TimeInterval { max(0, totalDuration - remaining(at: now)) }

    func progress(at now: Date = Date()) -> Double {
        guard totalDuration > 0 else { return 1 }
        return min(1, max(0, elapsed(at: now) / totalDuration))
    }

    func paused(at now: Date = Date()) -> FocusSession {
        guard status == .running else { return self }
        var s = self
        let r = remaining(at: now)
        s.status = .paused
        s.remainingAtPause = r
        s.effectiveEndAt = now.addingTimeInterval(r)
        s.pausedAt = now
        s.interruptions.append(Interruption(stoppedAt: now, resumedAt: nil))
        return s
    }

    func resumed(at now: Date = Date()) -> FocusSession {
        guard status == .paused else { return self }
        var s = self
        let r = remainingAtPause ?? remaining(at: now)
        s.status = .running
        s.effectiveEndAt = now.addingTimeInterval(r)
        s.remainingAtPause = nil
        s.pausedAt = nil
        if let i = s.interruptions.indices.last, s.interruptions[i].resumedAt == nil { s.interruptions[i].resumedAt = now }
        return s
    }

    /// Change the total length, keeping elapsed time. Nil if not past elapsed time.
    func withDuration(_ duration: TimeInterval, now: Date = Date()) -> FocusSession? {
        let d = min(max(1, duration), Self.maxDuration)
        let e = elapsed(at: now)
        let newRemaining = d - e
        guard newRemaining > 0 else { return nil }
        var s = self
        s.startedAt = now.addingTimeInterval(-e)
        s.targetEndAt = s.startedAt.addingTimeInterval(d)
        s.effectiveEndAt = now.addingTimeInterval(newRemaining)
        if s.status == .paused { s.remainingAtPause = newRemaining }
        return s
    }
}

struct Interruption: Codable, Equatable, Hashable {
    var stoppedAt: Date
    var resumedAt: Date?
}

/// Position in a cycle. Steps alternate session / break; the last break is a long break.
struct CyclePosition: Codable, Equatable {
    var step = 0

    static func steps(cycle: Int) -> Int { max(1, cycle) * 2 }
    func phase(cycle: Int) -> Phase {
        let c = max(1, cycle)
        if step % 2 == 0 { return .focus }
        return step == c * 2 - 1 ? .longBreak : .shortBreak
    }
    /// 0-based index of the focus session this step belongs to.
    var focusIndex: Int { step / 2 }
    func next(cycle: Int) -> CyclePosition { CyclePosition(step: (step + 1) % Self.steps(cycle: cycle)) }
    func previous(cycle: Int) -> CyclePosition { CyclePosition(step: max(0, step - 1)) }
}

/// What OpenDoro does on screen as a session or break ends.
enum CompletionCue {
    /// The phase whose colour the screen edges glow in, or nil for no glow. The glow is in the
    /// colour of what comes next, as the window and the menu bar turn to it: the break's colour
    /// as a break begins, the session's as a break ends. (In the colour of what had ended, a break
    /// glow came once the break was already over.) Something that ran out a while ago, while the
    /// Mac slept or OpenDoro wasn't running, ends quietly: no glow out of the blue on waking.
    static func glow(next: Phase, overdue: TimeInterval) -> Phase? {
        overdue > lateAfter ? nil : next
    }
    /// Seconds past its end after which a session counts as having ended while you were away.
    static let lateAfter: TimeInterval = 30
}

enum EngineSelfTest {
    static func run() -> Bool {
        var ok = true
        func check(_ c: Bool, _ msg: String) { if !c { ok = false; print("FAIL:", msg) } else { print("ok  ", msg) } }
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var s = FocusSession(phase: .focus, duration: 1500, now: t0)
        check(s.remaining(at: t0.addingTimeInterval(100)) == 1400, "remaining while running")
        s = s.paused(at: t0.addingTimeInterval(100))
        check(s.remaining(at: t0.addingTimeInterval(1000)) == 1400, "remaining frozen while stopped")
        s = s.resumed(at: t0.addingTimeInterval(1000))
        check(s.remaining(at: t0.addingTimeInterval(1000)) == 1400, "remaining after resume")
        check(s.interruptions.count == 1 && s.interruptions[0].resumedAt != nil, "interruption recorded")
        check(s.withDuration(3000, now: t0.addingTimeInterval(1000))?.remaining(at: t0.addingTimeInterval(1000)) == 2900, "extend keeps elapsed")
        check(s.withDuration(50, now: t0.addingTimeInterval(1000)) == nil, "reject shorter than elapsed")
        var p = CyclePosition()
        var seq: [Phase] = []
        for _ in 0..<8 { seq.append(p.phase(cycle: 4)); p = p.next(cycle: 4) }
        check(seq == [.focus, .shortBreak, .focus, .shortBreak, .focus, .shortBreak, .focus, .longBreak], "cycle of 4")
        check(p.step == 0, "cycle wraps")
        check(CyclePosition(step: 1).phase(cycle: 1) == .longBreak, "cycle of 1 is one session + long break")
        let today = Calendar.current.startOfDay(for: Date())
        func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: today)!.addingTimeInterval(3600) }
        check(Streaks.compute(days: [day(0), day(1), day(3)]).current == 3, "rest day keeps streak (gap ≤ 3 days)")
        check(Streaks.compute(days: [day(0), day(4)]).current == 1, "gap of 4 days breaks streak")
        check(Streaks.compute(days: [day(5), day(6)]).current == 0, "old streak expired")
        check(Streaks.compute(days: [day(5), day(6), day(10)]).max == 2, "max streak")
        check(WebBlocker.matches("https://www.facebook.com/feed", entry: "facebook"), "keyword match")
        check(!WebBlocker.matches("https://business.facebook.com", entry: "*https://www.facebook.com"), "exact prefix rule")
        check(WebBlocker.matches("https://www.facebook.com", entry: "*https://www.facebook.com"), "exact URL match")

        // Data saved before the Flow → Session rename still loads.
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let oldRecord = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","phase":"flow","title":"Report","startedAt":"2026-01-01T09:00:00Z","endedAt":"2026-01-01T09:25:00Z","plannedSeconds":1500,"focusedSeconds":1500,"completed":true,"interruptions":[]}"#
        let rec = try? dec.decode(SessionRecord.self, from: Data(oldRecord.utf8))
        check(rec?.phase == .focus, "old \"flow\" record decodes as focus")
        let reencoded = rec.flatMap { try? enc.encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? ""
        check(reencoded.contains(#""phase":"focus""#) && !reencoded.contains("flow"), "record is saved with the new name")
        check((try? dec.decode(Phase.self, from: Data(#""focus""#.utf8))) == .focus, "new phase name decodes")
        check((try? dec.decode(Phase.self, from: Data(#""nonsense""#.utf8))) == nil, "unknown phase is rejected")
        let oldDurations = #"{"flowMinutes":50,"shortBreakMinutes":10,"longBreakMinutes":20,"cycle":3,"startBreakAutomatically":true,"startFlowAutomatically":true}"#
        let dc = try? dec.decode(DurationConfig.self, from: Data(oldDurations.utf8))
        check(dc?.focusMinutes == 50 && dc?.cycle == 3 && dc?.startSessionsAutomatically == true, "old duration keys load")
        let oldSettings = #"{"durations":{"flowMinutes":45},"flowCompleteSound":"Ping","titleInMenuBarIcon":true}"#
        let st = try? dec.decode(AppSettings.self, from: Data(oldSettings.utf8))
        check(st?.durations.focusMinutes == 45 && st?.sessionCompleteSound == "Ping" && st?.labelInMenuBarIcon == true, "old settings keys load")
        check(st?.schemaVersion == 1, "unversioned settings count as version 1")
        check(AppSettings().schemaVersion == AppSettings.currentSchemaVersion, "new settings start at the current version")
        let newSettings = #"{"sessionCompleteSound":"Hero","flowCompleteSound":"Ping"}"#
        check((try? dec.decode(AppSettings.self, from: Data(newSettings.utf8)))?.sessionCompleteSound == "Hero", "new key wins over old key")
        let savedSettings = (try? enc.encode(AppSettings())).map { String(decoding: $0, as: UTF8.self) } ?? "flow"
        check(!savedSettings.contains("flow") && !savedSettings.contains("titleInMenuBarIcon"), "settings are saved without old key names")

        // Backup before an upgrade copies every saved file.
        let realDir = Store.directory
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("opendoro-selftest-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        Store.directory = tmp
        Store.save(AppSettings(), "settings"); Store.save([rec].compactMap { $0 }, "sessions")
        let backedUp = Store.backUp(label: "v1", now: t0)
        let backups = (try? FileManager.default.contentsOfDirectory(atPath: tmp.path))?.filter { $0.hasPrefix("Backup-") } ?? []
        let copied = backups.first.flatMap { try? FileManager.default.contentsOfDirectory(atPath: tmp.appendingPathComponent($0).path) } ?? []
        check(backedUp && backups.count == 1 && Set(copied) == ["settings.json", "sessions.json"], "backup copies all data files")
        Store.directory = realDir
        try? FileManager.default.removeItem(at: tmp)

        checkMigration(check, t0: t0)
        checkColors(check)
        check(CompletionCue.glow(next: .shortBreak, overdue: 0.2) == .shortBreak, "a session's end glows in the break's colour")
        check(CompletionCue.glow(next: .focus, overdue: 0.2) == .focus, "a break's end glows in the session's colour, not the break's")
        check(CompletionCue.glow(next: .focus, overdue: 600) == nil, "a break that ended while the Mac slept doesn't glow on waking")
        return ok
    }
}
