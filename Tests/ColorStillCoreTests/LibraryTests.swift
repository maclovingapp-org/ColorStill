import Foundation
import Testing
@testable import ColorStillCore

@Suite("History")
struct HistoryTests {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let red = ColorValue(red8: 255, green8: 0, blue8: 0)
    let blue = ColorValue(red8: 0, green8: 0, blue8: 255)

    private func ids() -> () -> UUID {
        var n = 0
        return {
            n += 1
            return UUID(uuidString: String(format: "00000000-0000-0000-0000-%012d", n))!
        }
    }

    @Test("Repeating the newest color does not add a duplicate")
    func sameColorTwice() {
        let makeID = ids()
        var list = HistoryReducer.record(red, source: .sampled, at: t0, into: [], policy: .init(), makeID: makeID)
        list = HistoryReducer.record(red, source: .sampled, at: t0.addingTimeInterval(60), into: list, policy: .init(), makeID: makeID)
        #expect(list.count == 1)
        #expect(list[0].date == t0.addingTimeInterval(60))
    }

    @Test("Near-identical values collapse at 8-bit precision")
    func quantizedDedup() {
        let a = ColorValue(red: 0.4, green: 0.4, blue: 0.4)
        let b = ColorValue(red: 0.4001, green: 0.4, blue: 0.3999)
        var list = HistoryReducer.record(a, source: .pasted, at: t0, into: [], policy: .init())
        list = HistoryReducer.record(b, source: .pasted, at: t0.addingTimeInterval(100), into: list, policy: .init())
        #expect(list.count == 1)
    }

    @Test("An older duplicate moves to the top and keeps its identifier")
    func moveToTop() {
        let makeID = ids()
        var list = HistoryReducer.record(red, source: .sampled, at: t0, into: [], policy: .init(), makeID: makeID)
        let redID = list[0].id
        list = HistoryReducer.record(blue, source: .sampled, at: t0.addingTimeInterval(1), into: list, policy: .init(), makeID: makeID)
        list = HistoryReducer.record(red, source: .sampled, at: t0.addingTimeInterval(2), into: list, policy: .init(), makeID: makeID)
        #expect(list.map(\.color.key) == [red.key, blue.key])
        #expect(list[0].id == redID)
    }

    @Test("Rapid edits coalesce into one entry; later edits start a new one")
    func coalescing() {
        let policy = HistoryPolicy(limit: 100, coalesceInterval: 20)
        var list = HistoryReducer.record(red, source: .sampled, at: t0, into: [], policy: policy)
        for step in 1...10 {
            let c = ColorValue(red8: 255, green8: step * 10, blue8: 0)
            list = HistoryReducer.record(c, source: .edited, at: t0.addingTimeInterval(Double(step)), into: list, policy: policy)
        }
        #expect(list.count == 2)
        #expect(list[0].color.rgb8 == (255, 100, 0))
        #expect(list[1].color.key == red.key)

        list = HistoryReducer.record(blue, source: .edited, at: t0.addingTimeInterval(100), into: list, policy: policy)
        #expect(list.count == 3)
    }

    @Test("History is trimmed to the limit, dropping the oldest")
    func limit() {
        var list: [HistoryEntry] = []
        for i in 0..<30 {
            list = HistoryReducer.record(ColorValue(red8: i, green8: 0, blue8: 0), source: .sampled, at: t0.addingTimeInterval(Double(i)), into: list, policy: HistoryPolicy(limit: 25))
        }
        #expect(list.count == 25)
        #expect(list.first?.color.rgb8.red == 29)
        #expect(list.last?.color.rgb8.red == 5)
    }

    @Test("Wide-gamut colors are not merged with their clipped sRGB twin")
    func wideGamutKey() {
        let p3 = ColorValue(displayP3Red: 1, green: 0, blue: 0)
        var list = HistoryReducer.record(red, source: .sampled, at: t0, into: [], policy: .init())
        list = HistoryReducer.record(p3, source: .sampled, at: t0.addingTimeInterval(1), into: list, policy: .init())
        #expect(list.count == 2)
    }
}

@Suite("Persistence")
struct PersistenceTests {
    func sampleSnapshot() -> LibrarySnapshot {
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        let id = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
        let color = ColorValue(red8: 18, green8: 140, blue8: 200, alpha: 0.75)
        return LibrarySnapshot(
            current: CurrentColorState(color: color, source: .sampled, sourceSpaceName: "Display P3"),
            history: [HistoryEntry(id: id, color: color, date: date, source: .sampled, sourceSpaceName: "Display P3")],
            favorites: [SavedColor(id: id, color: color, addedAt: date)],
            palettes: [Palette(id: id, name: "Brand", colors: [SavedColor(id: id, color: color, addedAt: date)], createdAt: date)]
        )
    }

    @Test("Encoding round trips exactly")
    func roundTrip() throws {
        let snapshot = sampleSnapshot()
        let decoded = try LibraryCodec.decode(try LibraryCodec.encode(snapshot))
        #expect(decoded == snapshot)
    }

    @Test("Encoding is deterministic")
    func deterministic() throws {
        let a = try LibraryCodec.encode(sampleSnapshot())
        let b = try LibraryCodec.encode(sampleSnapshot())
        #expect(a == b)
        let text = String(decoding: a, as: UTF8.self)
        #expect(text.contains("\"version\" : 1"))
    }

    @Test("Missing collections decode as empty")
    func lenient() throws {
        let snapshot = try LibraryCodec.decode(Data(#"{"version": 1}"#.utf8))
        #expect(snapshot.history.isEmpty)
        #expect(snapshot.palettes.isEmpty)
        #expect(snapshot.current == nil)
    }

    @Test("File save and load, including first launch and corrupt files")
    func fileLifecycle() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ColorStillTests-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = LibraryFile(url: dir.appendingPathComponent("Library.json"))

        guard case .missing = file.load() else { Issue.record("Expected missing"); return }

        try file.save(sampleSnapshot())
        guard case .loaded(let loaded) = file.load() else { Issue.record("Expected loaded"); return }
        #expect(loaded == sampleSnapshot())

        try Data("{ not json".utf8).write(to: file.url)
        guard case .recovered(let backup, _) = file.load() else { Issue.record("Expected recovery"); return }
        #expect(backup != nil)
        #expect(FileManager.default.fileExists(atPath: backup!.path))
        guard case .missing = file.load() else { Issue.record("Corrupt file should be moved aside"); return }
    }
}

@Suite("Naming")
struct NamingTests {
    @Test("Descriptions for representative colors", arguments: [
        ("#000000", "Near Black"), ("#FFFFFF", "White"), ("#808080", "Gray"),
        ("#FF0000", "Vivid Red"), ("#0000FF", "Vivid Blue"), ("#8B4513", "Brown"),
    ])
    func descriptions(hex: String, expected: String) throws {
        #expect(ColorNamer.describe(try ColorParser.parse(hex)) == expected)
    }

    @Test("Nearest CSS name")
    func nearest() throws {
        #expect(ColorNamer.nearestCSSName(try ColorParser.parse("#FF6347")).name == "tomato")
        #expect(ColorNamer.nearestCSSName(try ColorParser.parse("#FF6347")).isExact)
        #expect(ColorNamer.nearestCSSName(try ColorParser.parse("#FE6448")).name == "tomato")
    }
}

@Suite("Saved color ordering")
struct SavedColorListTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func list(_ hexes: [String]) throws -> [SavedColor] {
        try hexes.map { SavedColor(color: try ColorParser.parse($0), addedAt: now) }
    }

    func hexes(_ list: [SavedColor]) -> [String] { list.map { ColorFormatter().hex($0.color) } }

    @Test("Moving an existing item down and up")
    func reorder() throws {
        let original = try list(["#111111", "#222222", "#333333", "#444444"])
        let down = SavedColorList.place([(original[0].color, original[0].id)], into: original, at: 3, now: now)
        #expect(hexes(down) == ["#222222", "#333333", "#111111", "#444444"])
        let up = SavedColorList.place([(original[3].color, original[3].id)], into: original, at: 0, now: now)
        #expect(hexes(up) == ["#444444", "#111111", "#222222", "#333333"])
        #expect(up[0].id == original[3].id)
    }

    @Test("Inserting new colors at a position and skipping duplicates")
    func insert() throws {
        let original = try list(["#111111", "#222222"])
        let red = try ColorParser.parse("#FF0000")
        let result = SavedColorList.place([(red, nil), (original[0].color, nil), (red, nil)], into: original, at: 1, now: now)
        #expect(hexes(result) == ["#111111", "#FF0000", "#222222"])
    }

    @Test("Out-of-range indexes are clamped")
    func clamped() throws {
        let original = try list(["#111111"])
        let blue = try ColorParser.parse("#0000FF")
        #expect(hexes(SavedColorList.place([(blue, nil)], into: original, at: 99, now: now)) == ["#111111", "#0000FF"])
        #expect(hexes(SavedColorList.place([(blue, nil)], into: original, at: -3, now: now)) == ["#0000FF", "#111111"])
    }
}
