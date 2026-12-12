import Foundation

/// Brings data saved by older versions up to date. Every step is safe to run again.
///
/// Data versions (`AppSettings.schemaVersion`):
/// - 1: no version saved; the focus phase was called Flow.
/// - 2: Flow renamed to Session (development builds only).
/// - 3: sessions had titles, and presets were separate from tags (2.1 beta 1 and 2).
/// - 4: no titles or presets: a session is a tag and the global durations (2.1 beta 3).
///
/// Most of the work is done by the tolerant decoders: old names are read in Models.swift and
/// SessionEngine.swift, titles in history are ignored, and the timer's state keeps only its
/// tag (TimerController.swift). After a backup, `rewrite` saves the data in the current form.
enum Migration {
    /// Saves the upgraded data and removes presets.json, which nothing reads any more.
    static func rewrite(tags: [Tag], records: [SessionRecord], state: PersistedState) {
        Store.save(tags, "tags")
        Store.save(records, "sessions")
        Store.save(state, "state")
        Store.save(nil as [Int]?, "presets")
    }
}

extension EngineSelfTest {
    /// The upgrade to data version 4 (`OpenDoro --self-test`).
    static func checkMigration(_ check: (Bool, String) -> Void, t0: Date) {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .iso8601
        let studyID = UUID(uuidString: "11111111-1111-1111-1111-111111111111")!
        let work = Tag(title: "Work", colorHex: "5B8DEF")

        check(normalizedTitle("  Deep work \n") == "Deep work" && normalizedTitle("   ") == nil && normalizedTitle(nil) == nil,
              "names are trimmed; a blank one is none")

        // Tags saved with a preset (version 1) or without (version 3) still load.
        let tagsJSON = #"[{"id":"11111111-1111-1111-1111-111111111111","title":"Study","colorHex":"9B59B6","usePreset":true,"preset":{"flowMinutes":50}},{"id":"22222222-2222-2222-2222-222222222222","title":"Work","colorHex":"5B8DEF"}]"#
        check((try? dec.decode([Tag].self, from: Data(tagsJSON.utf8)))?.map(\.title) == ["Study", "Work"], "old tags still load")
        check(!((try? enc.encode([work])).map { String(decoding: $0, as: UTF8.self) } ?? "usePreset").contains("usePreset"),
              "tags are saved without preset fields")

        // Timer state from versions 1–2 (tag on its own) and 3 (tag inside a setup).
        let v1 = #"{"position":{"step":2},"title":"Flow","tagID":"11111111-1111-1111-1111-111111111111"}"#
        let s1 = try? dec.decode(PersistedState.self, from: Data(v1.utf8))
        check(s1?.position.step == 2 && s1?.tagID == studyID, "version 1 timer state keeps its position and tag")
        let v3 = #"{"position":{"step":1},"setup":{"title":"Read","tagID":"11111111-1111-1111-1111-111111111111","presetID":"33333333-3333-3333-3333-333333333333"}}"#
        let s3 = try? dec.decode(PersistedState.self, from: Data(v3.utf8))
        check(s3?.position.step == 1 && s3?.tagID == studyID, "version 3 timer state keeps its tag; title and preset go")
        let saved = s3.flatMap { try? enc.encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? "setup"
        check(!saved.contains("setup") && !saved.contains("Read") && !saved.contains("preset"), "timer state is saved with just the tag")
        let round = s3.flatMap { try? enc.encode($0) }.flatMap { try? dec.decode(PersistedState.self, from: $0) }
        check(round?.tagID == studyID && round?.position.step == 1, "timer state round-trips")

        // History: titles are dropped; sessions show their tag.
        let oldRecord = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","phase":"focus","title":"Report","tagID":"11111111-1111-1111-1111-111111111111","startedAt":"2026-01-01T09:00:00Z","endedAt":"2026-01-01T09:25:00Z","plannedSeconds":1500,"focusedSeconds":1500,"completed":true,"interruptions":[]}"#
        let r = try? dec.decode(SessionRecord.self, from: Data(oldRecord.utf8))
        check(r?.tagID == studyID && r?.focusedSeconds == 1500, "a titled record still loads")
        let rs = r.flatMap { try? enc.encode($0) }.map { String(decoding: $0, as: UTF8.self) } ?? "Report"
        check(!rs.contains("Report") && !rs.contains("title"), "records are saved without their title")
        let br = SessionRecord(phase: .shortBreak, tagID: work.id, startedAt: t0, endedAt: t0, plannedSeconds: 60, focusedSeconds: 60, completed: true)
        check(r?.label(tag: work) == "Work" && r?.label(tag: nil) == "Session" && br.label(tag: work) == "Short Break",
              "history shows the tag, else Session; breaks show their name")

        // The rewrite removes presets.json and saves the rest; running it again changes nothing.
        let realDir = Store.directory
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("opendoro-migrate-\(UUID().uuidString)")
        try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
        Store.directory = tmp
        try? Data("[]".utf8).write(to: tmp.appendingPathComponent("presets.json"))
        check(Store.hasSavedData, "presets.json alone counts as saved data")
        let state = PersistedState(position: CyclePosition(step: 3), session: nil, tagID: studyID)
        Migration.rewrite(tags: [work], records: [r].compactMap { $0 }, state: state)
        Migration.rewrite(tags: [work], records: [r].compactMap { $0 }, state: state)
        check(!Store.exists("presets") && Store.load("state", as: PersistedState.self)?.tagID == studyID
              && Store.load("sessions", as: [SessionRecord].self)?.count == 1, "the upgrade removes presets and keeps history")
        Store.directory = realDir
        try? FileManager.default.removeItem(at: tmp)
    }
}
