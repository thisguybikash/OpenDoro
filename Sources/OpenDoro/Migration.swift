import Foundation

/// Brings data saved by older versions up to date. Every step is safe to run again.
///
/// Data versions (`AppSettings.schemaVersion`):
/// - 1: no version saved; the focus phase was called Flow.
/// - 2: Flow renamed to Session (development builds only).
/// - 3: presets are separate from tags, and the session setup replaces the free-text title.
///
/// The rename needs no step here: old names are read by the tolerant decoders in
/// Models.swift and SessionEngine.swift.
enum Migration {
    /// A tag as saved before version 3, when it could carry its own durations.
    struct LegacyTag: Decodable {
        var id: UUID
        var usePreset: Bool?
        var preset: DurationConfig?
    }

    /// Adds a pinned preset for every tag that had "Use Preset" on, in tag order. Each
    /// preset reuses its tag's id, so running this again adds nothing.
    static func presets(from tags: [LegacyTag], existing: [Preset], now: Date) -> [Preset] {
        var out = existing
        var order = (existing.filter(\.pinned).map(\.order).max() ?? -1) + 1
        for t in tags where t.usePreset == true && !out.contains(where: { $0.id == t.id }) {
            out.append(Preset(id: t.id, title: nil, tagID: t.id, durations: t.preset ?? DurationConfig(),
                              pinned: true, lastUsedAt: now, order: order))
            order += 1
        }
        return out
    }

    /// Drops placeholder titles: "Flow" on a session, or a break's own name.
    static func records(_ records: [SessionRecord]) -> [SessionRecord] {
        records.map { r in
            var r = r
            let t = normalizedTitle(r.title)
            let placeholder = r.phase.isBreak ? r.phase.title : "Flow"
            r.title = t == placeholder ? nil : t
            return r
        }
    }

    /// Cleans the saved title and points the setup at its tag's preset, which the old
    /// app used whenever that tag was selected.
    static func setup(_ s: SessionSetup, legacyTags: [LegacyTag]) -> SessionSetup {
        var s = s
        let t = normalizedTitle(s.title)
        s.title = t == "Flow" ? nil : t
        if s.presetID == nil, let tag = s.tagID, legacyTags.contains(where: { $0.id == tag && $0.usePreset == true }) {
            s.presetID = tag
        }
        return s
    }
}

extension EngineSelfTest {
    /// Presets, recents and the upgrade to data version 3 (`OpenDoro --self-test`).
    static func checkPresetsAndMigration(_ check: (Bool, String) -> Void, t0: Date) {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        func at(_ s: Double) -> Date { t0.addingTimeInterval(s) }

        // Titles
        check(normalizedTitle("  Deep work \n") == "Deep work" && normalizedTitle("   ") == nil && normalizedTitle(nil) == nil,
              "titles are trimmed; a blank title means untitled")
        let work = Tag(title: "Work", colorHex: "5B8DEF")
        let dd = DurationConfig()
        var d50 = dd; d50.focusMinutes = 50
        check(Preset(title: nil, tagID: work.id, durations: dd, pinned: true, lastUsedAt: t0).name(tags: [work]) == "Work"
              && Preset(title: " ", tagID: nil, durations: dd, pinned: true, lastUsedAt: t0).name(tags: []) == "Session",
              "a preset without a title is named after its tag, else Session")

        // Recents and presets
        var list: [Preset] = []
        let a = list.remember(title: "Report", tagID: nil, durations: dd, pin: false, now: at(0))
        let a2 = list.remember(title: " Report ", tagID: nil, durations: dd, pin: false, now: at(1))
        check(a == a2 && list.count == 1 && list[0].lastUsedAt == at(1), "the same title, tag and durations reuse a recent")
        let b = list.remember(title: "Report", tagID: nil, durations: d50, pin: false, now: at(2))
        check(b != a && list.recents.map(\.id) == [b, a], "other durations make a new recent; newest first")
        let a3 = list.remember(title: "Report", tagID: nil, durations: dd, pin: true, now: at(3))
        check(a3 == a && list.pinned.map(\.id) == [a] && list.recents.map(\.id) == [b], "saving as a preset pins the matching recent")
        check(list.remember(title: "Report", tagID: nil, durations: dd, pin: false, now: at(4)) == a && list.count == 2,
              "a matching preset is reused before adding a recent")
        let plan = list.remember(title: "Plan", tagID: work.id, durations: dd, pin: true, now: at(5))
        list.movePinned(plan, by: -1)
        check(list.pinned.map(\.id) == [plan, a], "presets can be reordered")
        list.movePinned(plan, by: -1)
        check(list.pinned.map(\.id) == [plan, a], "moving past the top does nothing")
        for i in 0..<8 { _ = list.remember(title: "T\(i)", tagID: nil, durations: dd, pin: false, now: at(10 + Double(i))) }
        check(list.recents.count == Preset.maxRecents && list.recents.first?.title == "T7" && list.pinned.count == 2,
              "Recents keeps the newest six and never drops presets")
        let inUse = list.recents.last!.id
        list.setPinned(a, false, now: at(30), keeping: inUse)
        check(list.recents.first?.id == a && list.recents.count == Preset.maxRecents + 1 && list.recents.contains { $0.id == inUse },
              "an unpinned preset becomes the newest recent; the recent in use is kept")
        list.setPinned(a, true, now: at(31), keeping: nil)
        check(list.pinned.map(\.id) == [plan, a] && list.recents.count == Preset.maxRecents, "pinning moves it back to the end of the presets")

        // Upgrade from data version 1 or 2
        let studyID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let tagsJSON = #"[{"id":"11111111-1111-1111-1111-111111111111","title":"Study","colorHex":"9B59B6","usePreset":true,"preset":{"flowMinutes":50,"shortBreakMinutes":10,"longBreakMinutes":20,"cycle":2,"startBreakAutomatically":false,"startFlowAutomatically":true}},{"id":"22222222-2222-2222-2222-222222222222","title":"Work","colorHex":"5B8DEF","usePreset":false,"preset":{"focusMinutes":30}}]"#
        let legacy = (try? dec.decode([Migration.LegacyTag].self, from: Data(tagsJSON.utf8))) ?? []
        let migrated = Migration.presets(from: legacy, existing: [], now: t0)
        check(migrated.count == 1 && migrated[0].id == studyID && migrated[0].tagID == studyID && migrated[0].title == nil
              && migrated[0].pinned && migrated[0].durations.focusMinutes == 50 && migrated[0].durations.cycle == 2
              && migrated[0].durations.startSessionsAutomatically, "a tag's preset becomes a pinned preset with its durations")
        check(Migration.presets(from: legacy, existing: migrated, now: at(60)) == migrated, "upgrading twice adds nothing")
        check((try? dec.decode([Tag].self, from: Data(tagsJSON.utf8)))?.map(\.title) == ["Study", "Work"], "old tags still load")
        check(!((try? enc.encode([work])).map { String(decoding: $0, as: UTF8.self) } ?? "usePreset").contains("usePreset"),
              "tags are saved without preset fields")

        let oldState = #"{"position":{"step":2},"title":"Flow","tagID":"11111111-1111-1111-1111-111111111111"}"#
        let st = try? dec.decode(PersistedState.self, from: Data(oldState.utf8))
        check(st?.position.step == 2 && st?.setup.tagID == studyID && st?.setup.title == "Flow", "old timer state loads")
        check(st.map { Migration.setup($0.setup, legacyTags: legacy) } == SessionSetup(title: nil, tagID: studyID, presetID: studyID),
              "the selected tag's preset stays in use; the Flow placeholder goes")
        check(Migration.setup(SessionSetup(title: " Essay ", tagID: work.id), legacyTags: legacy) == SessionSetup(title: "Essay", tagID: work.id),
              "a typed title is kept; a tag without a preset gets none")
        let state = PersistedState(position: CyclePosition(step: 1), session: nil, setup: SessionSetup(title: "Read", tagID: nil, presetID: studyID))
        let round = (try? enc.encode(state)).flatMap { try? dec.decode(PersistedState.self, from: $0) }
        check(round?.setup == state.setup && round?.position.step == 1, "timer state is saved with its setup")

        func rec(_ p: Phase, _ t: String?) -> SessionRecord {
            SessionRecord(phase: p, title: t, tagID: nil, startedAt: t0, endedAt: t0, plannedSeconds: 60, focusedSeconds: 60, completed: true)
        }
        let cleaned = Migration.records([rec(.focus, "Flow"), rec(.focus, "Report"), rec(.shortBreak, "Short Break"), rec(.longBreak, "Walk")])
        check(cleaned.map(\.title) == [nil, "Report", nil, "Walk"], "placeholder titles are dropped from history")
        check(cleaned[0].label(tag: work) == "Work" && cleaned[0].label(tag: nil) == "Session" && cleaned[2].label(tag: work) == "Short Break",
              "untitled history shows the tag, else Session; breaks show their name")
    }
}
