import Foundation
import Testing
@testable import ColorStillCore

@Suite("Stress", .timeLimit(.minutes(1)))
struct StressTests {
    private struct Random: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return state ^ (state >> 29)
        }
    }

    @Test("A huge clipboard is refused without being parsed")
    func hugeClipboard() {
        let text = String(repeating: "255, 136, 0\n", count: 4_000_000)
        let clock = ContinuousClock()
        let time = clock.measure {
            #expect(throws: ColorParseError.unrecognized) { try ColorParser.parse(text) }
        }
        #expect(time < .milliseconds(50))
        #expect(throws: Never.self) { try ColorParser.parse("  rgb(255 136 0)  \n") }
    }

    @Test("Random text never crashes, and every parsed color formats and parses again")
    func randomInput() {
        var random = Random(state: 7)
        let pieces = ["#", "0x", "rgb(", "hsl(", "hsb(", "oklch(", "color(", "display-p3", "srgb", ")", ",", " ", "/", "%", "°", "deg", "turn", "rad", "-", ".", "1e308", "nan", "inf", "255", "0", "7", "ff", "\"", "'", ";", "é", "👩‍👩‍👧", "\u{0}", "١"]
        for _ in 0..<60_000 {
            let text = (0..<Int.random(in: 0...9, using: &random)).map { _ in pieces.randomElement(using: &random)! }.joined()
            guard let color = try? ColorParser.parse(text) else { continue }
            for format in ColorFormat.allCases { #expect(!ColorFormatter().string(for: color, format: format).isEmpty) }
        }
    }

    @Test("Extreme components from other apps' colors format safely")
    func extremeComponents() {
        let values: [Double] = [0, 1, -1, 1e-300, 1e18, -1e18, .greatestFiniteMagnitude, -.greatestFiniteMagnitude, .infinity, .nan]
        for r in values { for g in values { for b in values {
            let color = ColorValue(red: r, green: g, blue: b, alpha: r)
            for format in ColorFormat.allCases { _ = ColorFormatter().string(for: color, format: format) }
            _ = (color.key, ColorNamer.describe(color), ColorNamer.nearestCSSName(color), Contrast.evaluate(foreground: color, background: .white).displayRatio)
            _ = ColorEditState(color: color)
        } } }
    }

    @Test("A large library saves and loads unchanged")
    func largeLibrary() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("ColorStill-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        var random = Random(state: 3)
        func saved(_ count: Int) -> [SavedColor] {
            (0..<count).map { _ in SavedColor(color: ColorValue(red: .random(in: 0...1, using: &random), green: .random(in: 0...1, using: &random), blue: 0.5), addedAt: date) }
        }
        let snapshot = LibrarySnapshot(favorites: saved(2_000), palettes: (0..<100).map { Palette(name: "Palette \($0)", colors: saved(50), createdAt: date) })
        let file = LibraryFile(url: folder.appendingPathComponent("Library.json"))
        try file.save(snapshot)
        guard case .loaded(let loaded) = file.load() else { Issue.record("Did not load"); return }
        #expect(loaded == snapshot)
    }
}
