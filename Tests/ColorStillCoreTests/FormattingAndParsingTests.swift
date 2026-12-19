import Foundation
import Testing
@testable import ColorStillCore

@Suite("Formatting")
struct FormattingTests {
    let orange = ColorValue(red8: 255, green8: 136, blue8: 0)
    let translucent = ColorValue(red8: 255, green8: 136, blue8: 0, alpha: 0.5)

    @Test("Every format for an opaque color")
    func opaque() {
        let f = ColorFormatter()
        #expect(f.string(for: orange, format: .hex) == "#FF8800")
        #expect(f.string(for: orange, format: .rgb) == "255, 136, 0")
        #expect(f.string(for: orange, format: .hsl) == "32°, 100%, 50%")
        #expect(f.string(for: orange, format: .hsb) == "32°, 100%, 100%")
        #expect(f.string(for: orange, format: .cssRGB) == "rgb(255, 136, 0)")
        #expect(f.string(for: orange, format: .cssHSL) == "hsl(32, 100%, 50%)")
        #expect(f.string(for: orange, format: .swiftUI) == "Color(red: 1.000, green: 0.533, blue: 0.000)")
        #expect(f.string(for: orange, format: .appKit) == "NSColor(srgbRed: 1.000, green: 0.533, blue: 0.000, alpha: 1.000)")
        #expect(f.string(for: orange, format: .cssDisplayP3).hasPrefix("color(display-p3 "))
        #expect(f.string(for: orange, format: .cssOKLCH).hasPrefix("oklch("))
    }

    @Test("Alpha appears automatically when transparent")
    func automaticAlpha() {
        let f = ColorFormatter()
        #expect(f.string(for: translucent, format: .hex) == "#FF880080")
        #expect(f.string(for: translucent, format: .cssRGB) == "rgba(255, 136, 0, 0.5)")
        #expect(f.string(for: translucent, format: .cssHSL) == "hsla(32, 100%, 50%, 0.5)")
        #expect(f.string(for: translucent, format: .swiftUI) == "Color(red: 1.000, green: 0.533, blue: 0.000, opacity: 0.500)")
        #expect(f.string(for: translucent, format: .appKit).hasSuffix("alpha: 0.500)"))
        #expect(f.string(for: translucent, format: .cssOKLCH).hasSuffix(" / 0.5)"))
    }

    @Test("Alpha modes and HEX options")
    func options() {
        var f = ColorFormatter(options: FormatOptions(uppercaseHex: false, hexIncludesHash: false, alphaMode: .always))
        #expect(f.string(for: orange, format: .hex) == "ff8800ff")
        #expect(f.string(for: orange, format: .cssRGB) == "rgba(255, 136, 0, 1)")
        f.options.alphaMode = .never
        #expect(f.string(for: translucent, format: .hex) == "ff8800")
        #expect(f.string(for: translucent, format: .cssRGB) == "rgb(255, 136, 0)")
    }

    @Test("Wide-gamut colors use Display P3 code initializers")
    func wideGamutCode() {
        let p3 = ColorValue(displayP3Red: 1, green: 0, blue: 0)
        let f = ColorFormatter()
        #expect(f.string(for: p3, format: .swiftUI) == "Color(.displayP3, red: 1.000, green: 0.000, blue: 0.000)")
        #expect(f.string(for: p3, format: .appKit) == "NSColor(displayP3Red: 1.000, green: 0.000, blue: 0.000, alpha: 1.000)")
        #expect(f.string(for: p3, format: .cssDisplayP3) == "color(display-p3 1 0 0)")
        #expect(f.string(for: p3, format: .hex) == "#FF0000") // clipped for sRGB formats
    }

    @Test("Number formatting is locale independent and rounds half away from zero")
    func numbers() {
        #expect(NumberText.fixed(0.5335, places: 3) == "0.534")
        #expect(NumberText.fixed(-0.0001, places: 2) == "0.00")
        #expect(NumberText.trimmed(0.5, places: 3) == "0.5")
        #expect(NumberText.trimmed(1, places: 3) == "1")
        #expect(NumberText.integer(49.5) == "50")
        #expect(NumberText.parse("0,5") == 0.5)
        #expect(NumberText.parse("12.5") == 12.5)
        #expect(NumberText.parse("1,000.5") == nil)
        #expect(NumberText.parse("abc") == nil)
    }

    @Test("Hue rounding wraps 359.6 to 0")
    func hueWrap() {
        #expect(ColorFormatter.hueText(359.6) == "0")
        #expect(ColorFormatter.hueText(359.4) == "359")
    }
}

@Suite("Parsing")
struct ParsingTests {
    @Test("HEX forms", arguments: [
        ("#FF8800", (255, 136, 0, 255)), ("ff8800", (255, 136, 0, 255)), ("#f80", (255, 136, 0, 255)),
        ("0xFF8800", (255, 136, 0, 255)), ("#FF880080", (255, 136, 0, 128)), ("#f808", (255, 136, 0, 136)),
        ("  #ff8800;  ", (255, 136, 0, 255)), ("\"#FF8800\"", (255, 136, 0, 255)),
    ])
    func hex(input: String, expected: (Int, Int, Int, Int)) throws {
        let c = try ColorParser.parse(input)
        #expect(c.rgb8 == (expected.0, expected.1, expected.2))
        #expect(c.alpha8 == expected.3)
    }

    @Test("RGB forms")
    func rgb() throws {
        #expect(try ColorParser.parse("rgb(255, 136, 0)").rgb8 == (255, 136, 0))
        #expect(try ColorParser.parse("rgb(255 136 0 / 50%)").alpha == 0.5)
        #expect(try ColorParser.parse("rgba(255,136,0,0.25)").alpha == 0.25)
        #expect(try ColorParser.parse("rgb(100% 0% 0%)").rgb8 == (255, 0, 0))
        #expect(try ColorParser.parse("255, 136, 0").rgb8 == (255, 136, 0))
        #expect(try ColorParser.parse("255 136 0").rgb8 == (255, 136, 0))
    }

    @Test("HSL, HSB, OKLCH and color() forms")
    func functional() throws {
        #expect(try ColorParser.parse("hsl(32, 100%, 50%)").rgb8 == (255, 136, 0))
        #expect(try ColorParser.parse("hsl(32deg 100% 50% / 0.5)").alpha == 0.5)
        #expect(try ColorParser.parse("hsla(0.5turn, 100%, 50%, 1)").rgb8 == (0, 255, 255))
        #expect(try ColorParser.parse("32°, 100%, 50%").rgb8 == (255, 136, 0))
        #expect(try ColorParser.parse("hsb(210, 67%, 60%)").rgb8 == (50, 102, 153))
        #expect(try ColorParser.parse("oklch(62.8% 0.2577 29.23)").rgb8 == (255, 0, 0))
        #expect(try ColorParser.parse("color(srgb 1 0.5 0)").rgb8 == (255, 128, 0))
        let p3 = try ColorParser.parse("color(display-p3 1 0 0)")
        #expect(!p3.isWithinSRGB)
    }

    @Test("Named colors")
    func named() throws {
        #expect(try ColorParser.parse("tomato").rgb8 == (255, 99, 71))
        #expect(try ColorParser.parse("RebeccaPurple").rgb8 == (102, 51, 153))
        #expect(try ColorParser.parse("transparent").alpha == 0)
    }

    @Test("Formatter output parses back to the same color", arguments: ColorFormat.allCases)
    func roundTrip(format: ColorFormat) throws {
        let color = ColorValue(red8: 18, green8: 140, blue8: 200, alpha: 0.5)
        let text = ColorFormatter().string(for: color, format: format)
        guard format != .swiftUI, format != .appKit, format != .hsb else { return } // code and bare HSB are output-only
        let parsed = try ColorParser.parse(text)
        let tolerance = (format == .hsl || format == .cssHSL) ? 3 : 1 // integer-rounded HSL loses a little precision
        #expect(abs(parsed.rgb8.red - 18) <= tolerance)
        #expect(abs(parsed.rgb8.green - 140) <= tolerance)
        #expect(abs(parsed.rgb8.blue - 200) <= tolerance)
        #expect(abs(parsed.alpha - 0.5) < 0.01)
    }

    @Test("Invalid input is rejected with a useful error", arguments: [
        "", "   ", "#GG0000", "#12345", "rgb(256, 0, 0)", "rgb(1, 2)", "hsl(10, 120%, 50%)",
        "rgba(0, 0, 0, 2)", "banana", "rgb(a, b, c)", "color(rec2020 1 0 0)", "1, 2, 3, 4, 5",
    ])
    func invalid(input: String) {
        #expect(throws: ColorParseError.self) { try ColorParser.parse(input) }
    }

    @Test("Error messages distinguish empty, unknown and out-of-range")
    func errorKinds() {
        #expect(throws: ColorParseError.empty) { try ColorParser.parse("") }
        #expect(throws: ColorParseError.unrecognized) { try ColorParser.parse("banana") }
        #expect(throws: ColorParseError.outOfRange("RGB values must be between 0 and 255.")) { try ColorParser.parse("rgb(300, 0, 0)") }
    }
}
