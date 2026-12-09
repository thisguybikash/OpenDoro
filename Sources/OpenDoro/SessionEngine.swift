import Foundation

enum Phase: String, Codable, CaseIterable, Identifiable {
    case flow, shortBreak, longBreak
    var id: String { rawValue }

    var title: String {
        switch self {
        case .flow: return "Flow"
        case .shortBreak: return "Short Break"
        case .longBreak: return "Long Break"
        }
    }

    var isBreak: Bool { self != .flow }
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

/// Position in a cycle. Steps alternate Flow / break; the last break is a long break.
struct CyclePosition: Codable, Equatable {
    var step = 0

    static func steps(cycle: Int) -> Int { max(1, cycle) * 2 }
    func phase(cycle: Int) -> Phase {
        let c = max(1, cycle)
        if step % 2 == 0 { return .flow }
        return step == c * 2 - 1 ? .longBreak : .shortBreak
    }
    /// 0-based index of the Flow this step belongs to.
    var flowIndex: Int { step / 2 }
    func next(cycle: Int) -> CyclePosition { CyclePosition(step: (step + 1) % Self.steps(cycle: cycle)) }
    func previous(cycle: Int) -> CyclePosition { CyclePosition(step: max(0, step - 1)) }
}

enum EngineSelfTest {
    static func run() -> Bool {
        var ok = true
        func check(_ c: Bool, _ msg: String) { if !c { ok = false; print("FAIL:", msg) } else { print("ok  ", msg) } }
        let t0 = Date(timeIntervalSince1970: 1_000_000)
        var s = FocusSession(phase: .flow, duration: 1500, now: t0)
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
        check(seq == [.flow, .shortBreak, .flow, .shortBreak, .flow, .shortBreak, .flow, .longBreak], "cycle of 4")
        check(p.step == 0, "cycle wraps")
        check(CyclePosition(step: 1).phase(cycle: 1) == .longBreak, "cycle of 1 is flow + long break")
        let today = Calendar.current.startOfDay(for: Date())
        func day(_ n: Int) -> Date { Calendar.current.date(byAdding: .day, value: -n, to: today)!.addingTimeInterval(3600) }
        check(Streaks.compute(days: [day(0), day(1), day(3)]).current == 3, "rest day keeps streak (gap ≤ 3 days)")
        check(Streaks.compute(days: [day(0), day(4)]).current == 1, "gap of 4 days breaks streak")
        check(Streaks.compute(days: [day(5), day(6)]).current == 0, "old streak expired")
        check(Streaks.compute(days: [day(5), day(6), day(10)]).max == 2, "max streak")
        check(WebBlocker.matches("https://www.facebook.com/feed", entry: "facebook"), "keyword match")
        check(!WebBlocker.matches("https://business.facebook.com", entry: "*https://www.facebook.com"), "exact prefix rule")
        check(WebBlocker.matches("https://www.facebook.com", entry: "*https://www.facebook.com"), "exact URL match")
        return ok
    }
}
