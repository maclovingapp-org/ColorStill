import Foundation
import Observation
import ColorStillCore

/// History, favorites and palettes, persisted as one JSON document in Application Support.
@MainActor
@Observable
final class LibraryStore {
    static var defaultURL: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return base.appendingPathComponent("com.macloving.colorstill", isDirectory: true).appendingPathComponent("Library.json")
    }

    private(set) var history: [HistoryEntry] = []
    private(set) var favorites: [SavedColor] = []
    private(set) var palettes: [Palette] = []
    private(set) var current: CurrentColorState?

    /// A human-readable description of the latest persistence problem, shown in the UI until dismissed.
    var persistenceIssue: String?

    @ObservationIgnored private let file: LibraryFile
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var isDirty = false
    /// Serial, so writes land in order; utility QoS keeps them out of the way of interaction.
    @ObservationIgnored private let writer = DispatchQueue(label: "com.macloving.colorstill.library-writer", qos: .utility)

    var fileURL: URL { file.url }

    init(url: URL = LibraryStore.defaultURL) {
        file = LibraryFile(url: url)
        switch file.load() {
        case .missing:
            break
        case .loaded(let snapshot):
            apply(snapshot)
        case .recovered(let backupURL, let reason):
            Log.persistence.error("Library could not be read: \(reason, privacy: .public)")
            if let backupURL {
                persistenceIssue = "Your saved colors couldn't be read, so ColorStill started fresh. The old file was kept as “\(backupURL.lastPathComponent)”."
            } else {
                persistenceIssue = "Your saved colors couldn't be read, so ColorStill started fresh."
            }
        }
    }

    private func apply(_ snapshot: LibrarySnapshot) {
        history = Array(snapshot.history.prefix(Preferences.historyLimit))
        favorites = snapshot.favorites
        palettes = snapshot.palettes
        current = snapshot.current
    }

    var snapshot: LibrarySnapshot {
        LibrarySnapshot(current: current, history: history, favorites: favorites, palettes: palettes)
    }

    // MARK: Saving

    private func scheduleSave() {
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            self?.flush(waitUntilWritten: false)
        }
    }

    /// Writes pending changes and waits for the write to finish (used when quitting).
    func saveNow() {
        flush(waitUntilWritten: true)
    }

    /// Captures the current library and writes it on the serial writer queue, so JSON encoding and
    /// disk I/O stay off the main thread. A synchronous flush goes through the same queue, after any
    /// write already in flight, so an older snapshot can never overwrite a newer one.
    private func flush(waitUntilWritten: Bool) {
        saveTask?.cancel()
        guard isDirty else {
            if waitUntilWritten { writer.sync {} }
            return
        }
        isDirty = false
        let snapshot = self.snapshot
        let file = self.file
        let write: @Sendable () -> Void = { [weak self] in
            do {
                try file.save(snapshot)
            } catch {
                Log.persistence.error("Library save failed: \(error.localizedDescription, privacy: .public)")
                let message = "ColorStill couldn't save your colors. \(error.localizedDescription)"
                Task { @MainActor in
                    self?.isDirty = true
                    self?.persistenceIssue = message
                }
            }
        }
        if waitUntilWritten {
            writer.sync(execute: write)
        } else {
            writer.async(execute: write)
        }
    }

    // MARK: Current

    func setCurrent(_ state: CurrentColorState) {
        guard current != state else { return }
        current = state
        scheduleSave()
    }

    // MARK: History

    func record(_ color: ColorValue, source: ColorSource, sourceSpaceName: String? = nil, at date: Date = .now) {
        history = HistoryReducer.record(
            color, source: source, sourceSpaceName: sourceSpaceName, at: date, into: history,
            policy: HistoryPolicy(limit: Preferences.historyLimit)
        )
        scheduleSave()
    }

    func applyHistoryLimit() {
        let limit = Preferences.historyLimit
        guard history.count > limit else { return }
        history = Array(history.prefix(limit))
        scheduleSave()
    }

    func removeHistory(_ ids: Set<HistoryEntry.ID>) {
        history.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    func clearHistory() {
        history.removeAll()
        scheduleSave()
    }

    // MARK: Favorites

    func isFavorite(_ color: ColorValue) -> Bool {
        let key = color.key
        return favorites.contains { $0.color.key == key }
    }

    /// Returns the new favorite state.
    @discardableResult
    func toggleFavorite(_ color: ColorValue) -> Bool {
        let key = color.key
        if favorites.contains(where: { $0.color.key == key }) {
            favorites.removeAll { $0.color.key == key }
            scheduleSave()
            return false
        }
        favorites.insert(SavedColor(color: color, addedAt: .now), at: 0)
        scheduleSave()
        return true
    }

    func addFavorites(_ colors: [ColorValue]) {
        for color in colors.reversed() where !isFavorite(color) {
            favorites.insert(SavedColor(color: color, addedAt: .now), at: 0)
        }
        scheduleSave()
    }

    func removeFavorites(_ ids: Set<SavedColor.ID>) {
        favorites.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    /// Reorders dragged favorites or inserts dropped colors at `index`.
    func placeFavorites(_ items: [(color: ColorValue, id: SavedColor.ID?)], at index: Int) {
        favorites = SavedColorList.place(items, into: favorites, at: index, now: .now)
        scheduleSave()
    }

    // MARK: Palettes

    func palette(_ id: Palette.ID) -> Palette? { palettes.first { $0.id == id } }

    func palettes(containing color: ColorValue) -> [Palette] {
        let key = color.key
        return palettes.filter { $0.colors.contains { $0.color.key == key } }
    }

    @discardableResult
    func createPalette(named proposed: String? = nil, colors: [ColorValue] = []) -> Palette.ID {
        let base = proposed?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "New Palette"
        var name = base
        var n = 2
        let existing = Set(palettes.map(\.name))
        while existing.contains(name) {
            name = "\(base) \(n)"
            n += 1
        }
        let palette = Palette(name: name, colors: colors.map { SavedColor(color: $0, addedAt: .now) }, createdAt: .now)
        palettes.append(palette)
        scheduleSave()
        return palette.id
    }

    func renamePalette(_ id: Palette.ID, to name: String) {
        guard let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty,
              let index = palettes.firstIndex(where: { $0.id == id }) else { return }
        palettes[index].name = trimmed
        scheduleSave()
    }

    func deletePalette(_ id: Palette.ID) {
        palettes.removeAll { $0.id == id }
        scheduleSave()
    }

    /// Adds colors that aren't already in the palette. Returns how many were added.
    @discardableResult
    func add(_ colors: [ColorValue], toPalette id: Palette.ID) -> Int {
        guard let index = palettes.firstIndex(where: { $0.id == id }) else { return 0 }
        var added = 0
        for color in colors {
            let key = color.key
            guard !palettes[index].colors.contains(where: { $0.color.key == key }) else { continue }
            palettes[index].colors.append(SavedColor(color: color, addedAt: .now))
            added += 1
        }
        if added > 0 { scheduleSave() }
        return added
    }

    func removeColors(_ ids: Set<SavedColor.ID>, fromPalette id: Palette.ID) {
        guard let index = palettes.firstIndex(where: { $0.id == id }) else { return }
        palettes[index].colors.removeAll { ids.contains($0.id) }
        scheduleSave()
    }

    func removeColor(_ color: ColorValue, fromPalette id: Palette.ID) {
        guard let index = palettes.firstIndex(where: { $0.id == id }) else { return }
        let key = color.key
        palettes[index].colors.removeAll { $0.color.key == key }
        scheduleSave()
    }

    /// Reorders dragged palette colors or inserts dropped colors at `position`.
    func placeColors(_ items: [(color: ColorValue, id: SavedColor.ID?)], inPalette id: Palette.ID, at position: Int) {
        guard let index = palettes.firstIndex(where: { $0.id == id }) else { return }
        palettes[index].colors = SavedColorList.place(items, into: palettes[index].colors, at: position, now: .now)
        scheduleSave()
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
