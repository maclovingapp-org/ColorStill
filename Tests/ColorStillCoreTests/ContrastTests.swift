import Foundation
import Testing
@testable import ColorStillCore

@Suite("Contrast")
struct ContrastTests {
    @Test("Black on white is 21:1 and passes everything")
    func extremes() {
        let result = Contrast.evaluate(foreground: .black, background: .white)
        #expect(abs(result.ratio - 21) < 1e-9)
        #expect(result.displayRatio == "21:1")
        #expect(WCAGCriterion.allCases.allSatisfy(result.passes))
    }

    @Test("Identical colors are 1:1 and fail everything")
    func identical() {
        let c = ColorValue(red8: 120, green8: 30, blue8: 200)
        let result = Contrast.evaluate(foreground: c, background: c)
        #expect(abs(result.ratio - 1) < 1e-9)
        #expect(!WCAGCriterion.allCases.contains(where: result.passes))
    }

    @Test("Ratio is symmetric")
    func symmetric() {
        let a = ColorValue(red8: 10, green8: 90, blue8: 200), b = ColorValue(red8: 250, green8: 240, blue8: 10)
        #expect(Contrast.ratio(a, b) == Contrast.ratio(b, a))
    }

    // Reference values from WebAIM's contrast checker.
    @Test("Known reference pairs", arguments: [
        ("#767676", "#FFFFFF", 4.54), ("#777777", "#FFFFFF", 4.47), ("#0000FF", "#FFFFFF", 8.59),
        ("#FF0000", "#FFFFFF", 3.99), ("#595959", "#FFFFFF", 7.0), ("#FFFFFF", "#0066CC", 5.57),
    ])
    func references(fg: String, bg: String, expected: Double) throws {
        let ratio = Contrast.ratio(try ColorParser.parse(fg), try ColorParser.parse(bg))
        #expect(abs(ratio - expected) < 0.01)
    }

    @Test("WCAG classification at the thresholds")
    func classification() throws {
        let passAA = Contrast.evaluate(foreground: try ColorParser.parse("#767676"), background: .white)
        #expect(passAA.passes(.aaNormal))
        #expect(passAA.passes(.aaaLarge))
        #expect(!passAA.passes(.aaaNormal))

        let failAA = Contrast.evaluate(foreground: try ColorParser.parse("#777777"), background: .white)
        #expect(!failAA.passes(.aaNormal))
        #expect(failAA.passes(.aaLarge))
        #expect(!failAA.passes(.aaaLarge))

        let red = Contrast.evaluate(foreground: try ColorParser.parse("#FF0000"), background: .white)
        #expect(red.passes(.aaLarge)) // 3.99:1
        #expect(!red.passes(.aaNormal))
    }

    @Test("Display never rounds a failing ratio up")
    func truncation() {
        #expect(ContrastResult(ratio: 4.4999).displayRatio == "4.49:1")
        #expect(ContrastResult(ratio: 7).displayRatio == "7:1")
        #expect(ContrastResult(ratio: 3.456).displayRatio == "3.45:1")
    }

    @Test("Translucent foreground is composited over the background")
    func alphaCompositing() {
        let halfBlack = ColorValue(red: 0, green: 0, blue: 0, alpha: 0.5)
        let result = Contrast.evaluate(foreground: halfBlack, background: .white)
        // 50% black on white composites to #808080 (≈ 3.95:1).
        let gray = ColorValue(red: 0.5, green: 0.5, blue: 0.5)
        #expect(abs(result.ratio - Contrast.ratio(gray, .white)) < 1e-9)
        #expect(Contrast.evaluate(foreground: ColorValue(red: 0, green: 0, blue: 0, alpha: 0), background: .white).ratio == 1)
    }

    @Test("Preferred text color")
    func textColor() {
        #expect(Contrast.prefersDarkText(on: .white))
        #expect(!Contrast.prefersDarkText(on: .black))
        #expect(Contrast.prefersDarkText(on: ColorValue(red8: 255, green8: 200, blue8: 0)))
    }
}
