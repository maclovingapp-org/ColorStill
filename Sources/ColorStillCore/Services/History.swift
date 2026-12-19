import Foundation

public struct HistoryPolicy: Hashable, Sendable {
    public static let limitChoices = [25, 50, 100, 250, 500]
    public static let defaultLimit = 100

    /// Maximum number of entries kept (oldest are dropped).
    public var limit: Int
    /// Consecutive edits within this interval refine a single entry instead of adding new ones.
    public var coalesceInterval: TimeInterval

    public init(limit: Int = HistoryPolicy.defaultLimit, coalesceInterval: TimeInterval = 20) {
        self.limit = max(1, limit)
        self.coalesceInterval = coalesceInterval
    }
}

/// Pure history rules, kept separate from storage so they can be tested deterministically.
public enum HistoryReducer {
    /// Records `color` at the top of `entries`.
    ///
    /// - The same color (at 8-bit precision) never appears twice: an existing entry moves to the top and keeps its ID.
    /// - A burst of edits within `coalesceInterval` updates the newest edited entry instead of adding noise.
    /// - The list is trimmed to `policy.limit`.
    public static func record(
        _ color: ColorValue,
        source: ColorSource,
        sourceSpaceName: String? = nil,
        at date: Date,
        into entries: [HistoryEntry],
        policy: HistoryPolicy,
        makeID: () -> UUID = UUID.init
    ) -> [HistoryEntry] {
        var list = entries
        let key = color.key

        if let first = list.first, first.color.key == key {
            list[0].date = date
            list[0].color = color
            if source == .sampled { list[0].source = .sampled; list[0].sourceSpaceName = sourceSpaceName }
            return trimmed(list, policy)
        }

        if source == .edited, let first = list.first, first.source == .edited,
           date.timeIntervalSince(first.date) < policy.coalesceInterval {
            list[0].color = color
            list[0].date = date
            list = [list[0]] + list.dropFirst().filter { $0.color.key != key }
            return trimmed(list, policy)
        }

        var entry = HistoryEntry(id: makeID(), color: color, date: date, source: source, sourceSpaceName: sourceSpaceName)
        if let existing = list.firstIndex(where: { $0.color.key == key }) {
            entry.id = list[existing].id
            list.remove(at: existing)
        }
        list.insert(entry, at: 0)
        return trimmed(list, policy)
    }

    static func trimmed(_ list: [HistoryEntry], _ policy: HistoryPolicy) -> [HistoryEntry] {
        list.count > policy.limit ? Array(list.prefix(policy.limit)) : list
    }
}

/// Ordering rules for favorites and palettes, which never contain the same color twice.
public enum SavedColorList {
    /// Places dragged colors at `index`.
    ///
    /// Items whose `id` is already in `list` are moved (reordering); other colors are inserted
    /// unless an equal color is already present. The index is interpreted against the original list.
    public static func place(
        _ incoming: [(color: ColorValue, id: SavedColor.ID?)],
        into list: [SavedColor],
        at index: Int,
        now: Date,
        makeID: () -> UUID = UUID.init
    ) -> [SavedColor] {
        var result = list
        var insertAt = min(max(index, 0), list.count)
        var placed: [SavedColor] = []
        for item in incoming {
            if let id = item.id, let position = result.firstIndex(where: { $0.id == id }) {
                if position < insertAt { insertAt -= 1 }
                placed.append(result.remove(at: position))
            } else {
                let key = item.color.key
                guard !result.contains(where: { $0.color.key == key }), !placed.contains(where: { $0.color.key == key }) else { continue }
                placed.append(SavedColor(id: makeID(), color: item.color, addedAt: now))
            }
        }
        result.insert(contentsOf: placed, at: min(insertAt, result.count))
        return result
    }
}
