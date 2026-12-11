import Foundation

// MARK: - Presets and recents

/// A reusable timer setup: an optional title, an optional tag and its own durations.
/// Pinned entries are the user's presets. Unpinned entries are recents, remembered
/// automatically for sessions started with a title or custom durations.
struct Preset: Codable, Identifiable, Equatable, Hashable {
    /// How many recents are kept, newest first.
    static let maxRecents = 6

    var id = UUID()
    var title: String?
    var tagID: UUID?
    var durations: DurationConfig
    var pinned: Bool
    var lastUsedAt: Date
    /// Position among the pinned presets.
    var order: Int = 0

    /// Name for menus and lists: the title, else the tag's name, else "Session".
    func name(tags: [Tag]) -> String {
        normalizedTitle(title) ?? tags.first { $0.id == tagID }?.title ?? Phase.focus.title
    }

    /// Whether this entry describes the same session as these values.
    func matches(title: String?, tagID: UUID?, durations: DurationConfig) -> Bool {
        normalizedTitle(self.title) == normalizedTitle(title) && self.tagID == tagID && self.durations == durations
    }
}

/// What the current (or next) session is for. `presetID` names the preset or recent
/// whose durations are in use; its title and tag are copied here when it is chosen.
/// With no preset, the default durations apply.
struct SessionSetup: Codable, Equatable, Hashable {
    var title: String?
    var tagID: UUID?
    var presetID: UUID?

    /// The title without surrounding spaces, or nil when there is none.
    var cleanTitle: String? { normalizedTitle(title) }
}

/// Trims spaces and line breaks; an empty title becomes nil.
func normalizedTitle(_ s: String?) -> String? {
    guard let t = s?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty else { return nil }
    return t
}

extension Array where Element == Preset {
    /// Presets in the user's order.
    var pinned: [Preset] { filter(\.pinned).sorted { $0.order < $1.order } }
    /// Recents, newest first.
    var recents: [Preset] { filter { !$0.pinned }.sorted { $0.lastUsedAt > $1.lastUsedAt } }

    func preset(_ id: UUID?) -> Preset? {
        guard let id else { return nil }
        return first { $0.id == id }
    }

    /// Remembers a session started with these values and returns the entry to use.
    /// An identical entry is reused (a preset before a recent) and marked as just used;
    /// otherwise a new recent is added. With `pin` the entry is kept as a preset.
    mutating func remember(title: String?, tagID: UUID?, durations: DurationConfig, pin: Bool, now: Date) -> UUID {
        let t = normalizedTitle(title)
        let match = firstIndex { $0.pinned && $0.matches(title: t, tagID: tagID, durations: durations) }
            ?? firstIndex { $0.matches(title: t, tagID: tagID, durations: durations) }
        let id: UUID
        if let i = match {
            self[i].lastUsedAt = now
            if pin && !self[i].pinned {
                self[i].order = nextPinnedOrder
                self[i].pinned = true
            }
            id = self[i].id
        } else {
            let p = Preset(title: t, tagID: tagID, durations: durations, pinned: pin, lastUsedAt: now,
                           order: pin ? nextPinnedOrder : 0)
            append(p)
            id = p.id
        }
        pruneRecents(keeping: id)
        return id
    }

    /// Adds a preset at the end of the user's order.
    mutating func addPinned(title: String?, tagID: UUID?, durations: DurationConfig, now: Date) -> UUID {
        let p = Preset(title: normalizedTitle(title), tagID: tagID, durations: durations, pinned: true,
                       lastUsedAt: now, order: nextPinnedOrder)
        append(p)
        return p.id
    }

    /// Marks an entry as just used, which moves a recent to the top.
    mutating func touch(_ id: UUID, now: Date) {
        if let i = firstIndex(where: { $0.id == id }) { self[i].lastUsedAt = now }
    }

    /// Pins a recent as a preset, or turns a preset back into the newest recent.
    mutating func setPinned(_ id: UUID, _ pin: Bool, now: Date, keeping active: UUID?) {
        guard let i = firstIndex(where: { $0.id == id }), self[i].pinned != pin else { return }
        if pin {
            self[i].order = nextPinnedOrder
        } else {
            self[i].lastUsedAt = now
        }
        self[i].pinned = pin
        pruneRecents(keeping: active)
    }

    /// Moves a preset up (negative) or down (positive) in the user's order.
    mutating func movePinned(_ id: UUID, by delta: Int) {
        var list = pinned
        guard let i = list.firstIndex(where: { $0.id == id }), list.indices.contains(i + delta) else { return }
        list.swapAt(i, i + delta)
        for (n, p) in list.enumerated() {
            if let k = firstIndex(where: { $0.id == p.id }) { self[k].order = n }
        }
    }

    /// Drops the oldest recents beyond the limit, never the one in use.
    mutating func pruneRecents(keeping active: UUID?) {
        let extra = Set(recents.dropFirst(Preset.maxRecents).map(\.id).filter { $0 != active })
        if !extra.isEmpty { removeAll { extra.contains($0.id) } }
    }

    private var nextPinnedOrder: Int { (filter(\.pinned).map(\.order).max() ?? -1) + 1 }
}
