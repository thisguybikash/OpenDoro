import AppKit
import SwiftUI

/// Shared, so Statistics keeps its period and filters while you use the timer and Settings.
@MainActor
final class StatsState: ObservableObject {
    static let shared = StatsState()
    @Published var period: StatPeriod = .week
    @Published var anchor = Date()
    @Published var unit: StatUnit = .count
    @Published var tagFilter: UUID?? = nil   // nil = all tags; .some(nil) = untagged
    @Published var showIncomplete = false
    @Published var page: Page = .overview { didSet { forward = Self.depth(page) >= Self.depth(oldValue) } }
    /// Whether the last move went deeper or back, for the side a page slides in from.
    private(set) var forward = true
    private static func depth(_ p: Page) -> Int {
        switch p { case .overview: return 0; case .sessions, .add: return 1; case .detail: return 2 }
    }
    @Published var confirmReset = false
    enum Page: Hashable { case overview, sessions, detail(UUID), add }

    /// One page back, as the pages' own back buttons go (Esc).
    func back() {
        switch page {
        case .detail: page = .sessions
        case .sessions, .add: page = .overview
        case .overview: break
        }
    }
}

/// Statistics in Flow's layout: D/W/M/Y segments, "‹ range – N Sessions ›", capsule bars,
/// streak card and calendar, then the session list.
struct StatisticsView: View {
    @ObservedObject var c: TimerController
    @ObservedObject private var s = StatsState.shared

    var body: some View {
        Group {
            switch s.page {
            case .overview: overview
            case .sessions: SessionsListPage(c: c, s: s)
            case .detail(let id): SessionDetailPage(c: c, s: s, id: id)
            case .add: AddSessionPage(c: c, s: s)
            }
        }
        .id(s.page)
        .transition(.page(forward: s.forward))
        .animation(Motion.page, value: s.page)
        .tint(Theme.accent)
        .alert("Reset Statistics?", isPresented: $s.confirmReset) {
            Button("Reset", role: .destructive) { c.resetStatistics() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("All recorded sessions will be deleted. This can't be undone.") }
    }

    private var filtered: [SessionRecord] {
        c.records.filter { r in
            guard r.phase == .focus, r.completed else { return false }
            if let f = s.tagFilter { return r.tagID == f }
            return true
        }
    }

    private var overview: some View {
        let iv = StatsMath.interval(s.period, containing: s.anchor)
        let inRange = filtered.filter { iv.contains($0.endedAt) }
        let buckets = StatsMath.buckets(inRange, s.period, s.anchor, unit: s.unit)
        let total = inRange.count
        let minutes = inRange.reduce(0) { $0 + $1.focusedSeconds } / 60

        return DetailPage(title: "Statistics", onBack: { MainRoute.shared.go(.timer) }, trailing: {
            Button { s.anchor = Date() } label: { Text("Today").font(.system(size: 12, weight: .medium)) }
                .glassLinkButtonStyle()
        }) {
                Picker("", selection: $s.period) {
                    ForEach(StatPeriod.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden()

                HStack {
                    Button { s.anchor = StatsMath.shift(s.anchor, s.period, by: -1) } label: { IconView(.chevronLeft, size: 16, weight: 1.6) }
                        .glassIconButtonStyle()
                        .help("Previous")
                    Spacer()
                    VStack(spacing: 2) {
                        Text(StatsMath.rangeLabel(s.period, s.anchor)).font(.system(size: 13, weight: .semibold))
                        Text(s.unit == .count ? "\(total) \(total == 1 ? "Session" : "Sessions")" : formatMinutes(minutes * 60))
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { s.anchor = StatsMath.shift(s.anchor, s.period, by: 1) } label: { IconView(.chevronRight, size: 16, weight: 1.6) }
                        .glassIconButtonStyle()
                        .help("Next")
                        .disabled(iv.end > Date())
                }
                .foregroundStyle(Theme.accentText)

                chart(buckets)
                    .frame(height: 180)

                HStack {
                    Picker("", selection: $s.unit) { ForEach(StatUnit.allCases) { Text($0.title).tag($0) } }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 140)
                    Spacer()
                    tagPicker
                }

                HStack(spacing: 10) {
                    statTile("Sessions", "\(total)")
                    statTile("Focused", formatMinutes(minutes * 60))
                    statTile("Avg / day", avgPerDay(inRange, iv))
                }

                streakCard

                SettingsSection(title: "Sessions") {
                    StandardRow(title: "All Sessions", value: "\(c.records.count)", icon: .list) { s.page = .sessions }
                    StandardRow(title: "Add Session", icon: .plus) { s.page = .add }
                }

                SettingsSection(title: "Data") {
                    StandardRow(title: "Export as CSV…", icon: .table, chevron: false) { export(csv: true) }
                    StandardRow(title: "Export as Text…", icon: .fileText, chevron: false) { export(csv: false) }
                    StandardRow(title: "Reset Statistics", chevron: false, role: .destructive) { s.confirmReset = true }
                }
        }
    }

    /// What the bars show, but not how many there are: stepping a week, Count or Time, or the tag
    /// filter changes grow and shrink them; a new period lays them out afresh, without animating.
    private var chartKey: String { "\(s.anchor.timeIntervalSinceReferenceDate)|\(s.unit)|\(String(describing: s.tagFilter))" }

    private func chart(_ buckets: [ChartBucket]) -> some View {
        let maxV = max(1, buckets.map(\.value).max() ?? 1)
        let labelEvery = buckets.count > 24 ? 5 : (buckets.count > 12 ? 3 : 1)
        let thin = buckets.count > 12
        return VStack(spacing: 6) {
            HStack(alignment: .bottom, spacing: thin ? 3 : 8) {
                ForEach(buckets) { b in
                    GeometryReader { g in
                        let w = min(g.size.width, thin ? 8 : 22)
                        ZStack(alignment: .bottom) {
                            Capsule().fill(Theme.accent.opacity(0.12)).frame(width: w)
                            if b.value > 0 {
                                Capsule().fill(Theme.accent)
                                    .frame(width: w, height: max(w, g.size.height * b.value / maxV))
                            }
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                    }
                    .help(s.unit == .count ? "\(b.label): \(Int(b.value))" : "\(b.label): \(Int(b.value)) min")
                }
            }
            .animation(Motion.reduceMotion ? nil : Motion.chart, value: chartKey)
            HStack(spacing: thin ? 3 : 8) {
                ForEach(buckets) { b in
                    Text(b.id % labelEvery == 0 ? b.label : " ")
                        .font(.system(size: 9)).foregroundStyle(.secondary)
                        .lineLimit(1).fixedSize()
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }

    private var tagPicker: some View {
        Menu {
            Button("All Tags") { s.tagFilter = nil }
            Button("Untagged") { s.tagFilter = .some(nil) }
            Divider()
            ForEach(c.tags) { t in Button(t.title) { s.tagFilter = .some(t.id) } }
        } label: {
            HStack(spacing: 4) {
                IconView(.tag, size: 14).foregroundStyle(.secondary)
                Text(tagFilterTitle)
            }.font(.system(size: 12))
        }
        .tagFilterMenuStyle()
        .fixedSize()
    }

    private var tagFilterTitle: String {
        switch s.tagFilter {
        case .none: return "All Tags"
        case .some(.none): return "Untagged"
        case .some(.some(let id)): return c.tags.first { $0.id == id }?.title ?? "Tag"
        }
    }

    private func statTile(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title.uppercased()).font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 16, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .cardSurface()
    }

    private func avgPerDay(_ rs: [SessionRecord], _ iv: DateInterval) -> String {
        let end = min(iv.end, Date())
        let days = max(1, Int(ceil(end.timeIntervalSince(iv.start) / 86_400)))
        return String(format: "%.1f", Double(rs.count) / Double(days))
    }

    private var streakCard: some View {
        let days = c.records.filter { $0.phase == .focus && $0.completed }.map(\.endedAt)
        let st = Streaks.compute(days: days)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CURRENT STREAK").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        IconView(.fire, size: 18, weight: 1.6).foregroundStyle(.secondary)
                            .alignmentGuide(.firstTextBaseline) { $0.height * 0.8 }
                        Text("\(st.current) \(st.current == 1 ? "day" : "days")").font(.system(size: 18, weight: .semibold))
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("MAX STREAK").font(.system(size: 10, weight: .medium)).foregroundStyle(.secondary)
                    Text("\(st.max) \(st.max == 1 ? "day" : "days")").font(.system(size: 18, weight: .semibold))
                }
            }
            StreakCalendar(days: Set(days.map { StatsMath.cal.startOfDay(for: $0) }))
            Text("Complete at least one session every three days to keep your streak.")
                .font(.system(size: 11)).foregroundStyle(.secondary)
        }
        .padding(12)
        .cardSurface()
    }

    private func export(csv: Bool) {
        let p = NSSavePanel()
        p.nameFieldStringValue = "OpenDoro Sessions." + (csv ? "csv" : "txt")
        p.allowedContentTypes = [csv ? .commaSeparatedText : .plainText]
        guard p.runModal() == .OK, let url = p.url else { return }
        let body = csv ? StatsMath.csv(c.records, tags: c.tags) : StatsMath.text(c.records, tags: c.tags)
        do { try body.write(to: url, atomically: true, encoding: .utf8) } catch { c.lastError = error.localizedDescription }
    }
}

/// Last 15 weeks as a GitHub-style grid of days with a completed session.
struct StreakCalendar: View {
    let days: Set<Date>
    var body: some View {
        let cal = StatsMath.cal
        let thisWeek = cal.dateInterval(of: .weekOfYear, for: Date())!.start
        let start = cal.date(byAdding: .weekOfYear, value: -14, to: thisWeek)!
        let today = cal.startOfDay(for: Date())
        HStack(spacing: 3) {
            ForEach(0..<15, id: \.self) { w in
                VStack(spacing: 3) {
                    ForEach(0..<7, id: \.self) { d in
                        let date = cal.date(byAdding: .day, value: w * 7 + d, to: start)!
                        RoundedRectangle(cornerRadius: 2.5)
                            .fill(date > today ? Color.clear : (days.contains(date) ? Theme.accent : Theme.accent.opacity(0.12)))
                            .frame(width: 13, height: 13)
                            .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(date == today ? Theme.accent : .clear, lineWidth: 1))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Sessions

enum Fmt {
    static let day: DateFormatter = { let f = DateFormatter(); f.dateStyle = .full; return f }()
    static let time: DateFormatter = { let f = DateFormatter(); f.timeStyle = .short; return f }()
    static let dateTime: DateFormatter = { let f = DateFormatter(); f.dateStyle = .medium; f.timeStyle = .short; return f }()
}

struct SessionsListPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var s: StatsState

    var body: some View {
        let list = c.records.filter { s.showIncomplete || $0.completed }.sorted { $0.startedAt > $1.startedAt }
        let groups = Dictionary(grouping: list) { StatsMath.cal.startOfDay(for: $0.startedAt) }
        let df = Fmt.day, tf = Fmt.time
        return DetailPage(title: "All Sessions", onBack: { s.page = .overview }) {
            SettingsSection {
                ToggleRow(title: "Show Incomplete Sessions", isOn: $s.showIncomplete)
            }
            if list.isEmpty {
                Text("No sessions yet. Completed sessions and breaks appear here.").foregroundStyle(.secondary).font(.system(size: 12))
            }
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                SettingsSection(title: df.string(from: day)) {
                    ForEach(groups[day]!) { r in
                        Button { s.page = .detail(r.id) } label: {
                            HStack(spacing: 10) {
                                Circle().fill(c.tags.first { $0.id == r.tagID }?.color ?? Theme.color(for: r.phase).opacity(r.phase.isBreak ? 0.5 : 1))
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.label(tag: c.tags.first { $0.id == r.tagID })).font(.system(size: 13)).foregroundStyle(r.completed ? Color.primary : Color.secondary)
                                    Text("\(tf.string(from: r.startedAt))–\(tf.string(from: r.endedAt))\(r.completed ? "" : " · incomplete")")
                                        .font(.system(size: 11)).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(formatMinutes(r.focusedSeconds)).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
                                IconView(.chevronRight, size: 14).foregroundStyle(.tertiary)
                            }
                            .padding(.horizontal, 12).frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.hoverRow)
                    }
                }
            }
        }
    }
}

struct SessionDetailPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var s: StatsState
    let id: UUID
    @StateObject private var confirm = Local(false)

    var body: some View {
        let f = Fmt.dateTime, tf = Fmt.time
        return DetailPage(title: "Session", onBack: { s.page = .sessions }) {
            if let r = c.records.first(where: { $0.id == id }) {
                SettingsSection {
                    SelectionRow(title: "Tag", selection: Binding(get: { r.tagID }, set: { v in var u = r; u.tagID = v; c.updateRecord(u) }),
                                 options: [nil] + c.tags.map { Optional($0.id) }) { id in c.tags.first { $0.id == id }?.title ?? "None" }
                }
                SettingsSection(title: "Details") {
                    info("Type", r.phase.title)
                    info("Started", f.string(from: r.startedAt))
                    info("Stopped", f.string(from: r.endedAt))
                    info("Duration", formatMinutes(r.focusedSeconds))
                    info("Duration With Interruptions", formatMinutes(r.durationWithInterruptions))
                    info("Completed", r.completed ? "Yes" : "No")
                }
                if !r.interruptions.isEmpty {
                    SettingsSection(title: "Interruptions (\(r.interruptions.count))") {
                        ForEach(Array(r.interruptions.enumerated()), id: \.offset) { _, i in
                            info("Stopped \(tf.string(from: i.stoppedAt))", resumedText(i))
                        }
                    }
                }
                SettingsSection {
                    StandardRow(title: "Delete Session", chevron: false, role: .destructive) { confirm.value = true }
                }
                .alert("Delete this session?", isPresented: $confirm.value) {
                    Button("Delete", role: .destructive) { c.deleteRecord(id); s.page = .sessions }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("This can't be undone.") }
            } else {
                Text("This session no longer exists.").foregroundStyle(.secondary)
            }
        }
    }

    private func resumedText(_ i: Interruption) -> String {
        guard let r = i.resumedAt else { return "—" }
        let mins = formatMinutes(r.timeIntervalSince(i.stoppedAt))
        return "Resumed " + Fmt.time.string(from: r) + " · " + mins
    }

    private func info(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.system(size: 13))
            Spacer()
            Text(v).font(.system(size: 13)).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 12).frame(minHeight: 36)
    }
}

@MainActor
final class ManualSession: ObservableObject {
    @Published var tagID: UUID?
    @Published var start = Date().addingTimeInterval(-25 * 60)
    @Published var minutes = 25
}

struct AddSessionPage: View {
    @ObservedObject var c: TimerController
    @ObservedObject var s: StatsState
    @StateObject private var n = ManualSession()

    var body: some View {
        DetailPage(title: "Add Session", onBack: { s.page = .overview }) {
            SettingsSection(footer: "Add a session you completed without the timer. It counts toward statistics and streaks.") {
                SelectionRow(title: "Tag", selection: $n.tagID, options: [nil] + c.tags.map { Optional($0.id) }) { id in
                    c.tags.first { $0.id == id }?.title ?? "None"
                }
                HStack {
                    Text("Started").font(.system(size: 13)); Spacer()
                    DatePicker("", selection: $n.start, in: ...Date()).labelsHidden()
                }.padding(.horizontal, 12).frame(minHeight: 40)
                HStack {
                    Text("Duration").font(.system(size: 13)); Spacer()
                    Stepper("\(n.minutes) min", value: $n.minutes, in: 1...240)
                }.padding(.horizontal, 12).frame(minHeight: 40)
            }
            HStack {
                Spacer()
                Button("Cancel") { s.page = .overview }
                    .glassButtonStyle()
                Button("Add") {
                    let secs = TimeInterval(n.minutes * 60)
                    c.addRecord(SessionRecord(phase: .focus, tagID: n.tagID, startedAt: n.start,
                                              endedAt: n.start.addingTimeInterval(secs), plannedSeconds: secs, focusedSeconds: secs, completed: true))
                    s.page = .overview
                }
                .keyboardShortcut(.defaultAction)
                .glassButtonStyle(prominent: true)
            }
        }
    }
}

private extension View {
    /// The tag filter: a glass pull-down button on macOS 26, borderless text before.
    @ViewBuilder func tagFilterMenuStyle() -> some View {
        if #available(macOS 26, *) {
            menuStyle(.button).buttonStyle(.glass).buttonBorderShape(.capsule).controlSize(.small).tint(nil)
        } else {
            menuStyle(.borderlessButton)
        }
    }
}
