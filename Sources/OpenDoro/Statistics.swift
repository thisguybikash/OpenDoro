import Foundation

enum StatPeriod: String, CaseIterable, Identifiable, Codable {
    case day = "D", week = "W", month = "M", year = "Y"
    var id: String { rawValue }
    var title: String {
        switch self {
        case .day: return "Day"
        case .week: return "Week"
        case .month: return "Month"
        case .year: return "Year"
        }
    }
}

enum StatUnit: String, CaseIterable, Identifiable, Codable {
    case count, time
    var id: String { rawValue }
    var title: String { self == .count ? "Count" : "Time" }
}

struct ChartBucket: Identifiable {
    let id: Int
    let label: String
    let start: Date
    let value: Double
}

/// Streak rules from Flow: a day with a completed session extends the streak; up to two
/// rest days in between keep it alive (one completed session at least every three days).
enum Streaks {
    struct Result { var current: Int; var max: Int; var start: Date? }

    static func compute(days input: [Date], today: Date = Date()) -> Result {
        let cal = Calendar.current
        let days = Array(Set(input.map { cal.startOfDay(for: $0) })).sorted()
        guard !days.isEmpty else { return Result(current: 0, max: 0, start: nil) }
        var best = 1, run = 1, runStart = days[0]
        var starts: [(Date, Int)] = []
        for i in 1..<days.count {
            let gap = cal.dateComponents([.day], from: days[i - 1], to: days[i]).day ?? 99
            if gap <= 3 { run += 1 } else { starts.append((runStart, run)); run = 1; runStart = days[i] }
            best = max(best, run)
        }
        starts.append((runStart, run))
        let sinceLast = cal.dateComponents([.day], from: days.last!, to: cal.startOfDay(for: today)).day ?? 99
        let alive = sinceLast < 3
        return Result(current: alive ? run : 0, max: best, start: alive ? runStart : nil)
    }
}

enum StatsMath {
    static let cal: Calendar = {
        var c = Calendar.current
        c.firstWeekday = 2
        return c
    }()

    /// The interval of `period` containing `anchor`.
    static func interval(_ period: StatPeriod, containing anchor: Date) -> DateInterval {
        let comp: Calendar.Component = [.day: .day, .week: .weekOfYear, .month: .month, .year: .year][period]!
        return cal.dateInterval(of: comp, for: anchor)!
    }

    static func shift(_ anchor: Date, _ period: StatPeriod, by n: Int) -> Date {
        let comp: Calendar.Component = [.day: .day, .week: .weekOfYear, .month: .month, .year: .year][period]!
        return cal.date(byAdding: comp, value: n, to: anchor)!
    }

    static func rangeLabel(_ period: StatPeriod, _ anchor: Date) -> String {
        let iv = interval(period, containing: anchor)
        let f = DateFormatter()
        switch period {
        case .day: f.dateStyle = .medium; return f.string(from: iv.start)
        case .week:
            f.setLocalizedDateFormatFromTemplate("MMMd")
            let end = cal.date(byAdding: .day, value: -1, to: iv.end)!
            let y = DateFormatter(); y.setLocalizedDateFormatFromTemplate("yyyy")
            return "\(f.string(from: iv.start))–\(f.string(from: end)), \(y.string(from: end))"
        case .month: f.setLocalizedDateFormatFromTemplate("MMMMyyyy"); return f.string(from: iv.start)
        case .year: f.setLocalizedDateFormatFromTemplate("yyyy"); return f.string(from: iv.start)
        }
    }

    /// Buckets: hours of a day, days of a week/month, months of a year.
    static func buckets(_ records: [SessionRecord], _ period: StatPeriod, _ anchor: Date, unit: StatUnit) -> [ChartBucket] {
        let iv = interval(period, containing: anchor)
        let sub: Calendar.Component
        let labelFmt: String
        switch period {
        case .day: sub = .hour; labelFmt = "H"
        case .week: sub = .day; labelFmt = "EEEEE"
        case .month: sub = .day; labelFmt = "d"
        case .year: sub = .month; labelFmt = "MMMMM"
        }
        let f = DateFormatter(); f.setLocalizedDateFormatFromTemplate(labelFmt)
        var out: [ChartBucket] = []
        var cursor = iv.start, i = 0
        while cursor < iv.end {
            let next = cal.date(byAdding: sub, value: 1, to: cursor)!
            let inBucket = records.filter { $0.endedAt >= cursor && $0.endedAt < next }
            let v = unit == .count ? Double(inBucket.count) : inBucket.reduce(0) { $0 + $1.focusedSeconds } / 60
            out.append(ChartBucket(id: i, label: f.string(from: cursor), start: cursor, value: v))
            cursor = next; i += 1
        }
        return out
    }

    static func csv(_ records: [SessionRecord], tags: [Tag]) -> String {
        let iso = ISO8601DateFormatter()
        func esc(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var lines = ["Type,Title,Tag,Started,Stopped,Duration (min),Duration With Interruptions (min),Interruptions,Completed"]
        for r in records.sorted(by: { $0.startedAt < $1.startedAt }) {
            let tag = tags.first { $0.id == r.tagID }?.title ?? ""
            lines.append([r.phase.title, esc(r.title ?? ""), esc(tag), iso.string(from: r.startedAt), iso.string(from: r.endedAt),
                          String(format: "%.1f", r.focusedSeconds / 60), String(format: "%.1f", r.durationWithInterruptions / 60),
                          "\(r.interruptions.count)", r.completed ? "yes" : "no"].joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func text(_ records: [SessionRecord], tags: [Tag]) -> String {
        let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short
        let tf = DateFormatter(); tf.timeStyle = .short
        return records.sorted { $0.startedAt < $1.startedAt }.map { r in
            let tag = tags.first { $0.id == r.tagID }.map { " [\($0.title)]" } ?? ""
            let title = normalizedTitle(r.title).map { ": \($0)" } ?? ""
            return "\(f.string(from: r.startedAt))–\(tf.string(from: r.endedAt))  \(r.phase.title)\(title)\(tag) · \(formatMinutes(r.focusedSeconds))\(r.completed ? "" : " (not completed)")"
        }.joined(separator: "\n") + "\n"
    }
}
