import Foundation
import Testing
@testable import ColorStillCore

private func close(_ a: Double, _ b: Double, _ tolerance: Double = 1e-6) -> Bool { abs(a - b) <= tolerance }

@Suite("Conversions")
struct ConversionTests {
    @Test("Known RGB → HSL values")
    func rgbToHSL() {
        let orange = ColorValue(red8: 255, green8: 136, blue8: 0)
        let hsl = orange.hsl
        #expect(close(hsl.hue, 32, 0.01))
        #expect(close(hsl.saturation, 1))
        #expect(close(hsl.lightness, 0.5))

        let gray = ColorValue(red8: 128, green8: 128, blue8: 128).hsl
        #expect(gray.hue == 0)
        #expect(gray.saturation == 0)
    }

    @Test("Known RGB → HSB values")
    func rgbToHSB() {
        let v = ColorValue(red8: 51, green8: 102, blue8: 153).hsb
        #expect(close(v.hue, 210, 0.01))
        #expect(close(v.saturation, 2.0 / 3.0))
        #expect(close(v.brightness, 0.6))
        #expect(ColorValue.black.hsb.brightness == 0)
    }

    @Test("HSL and HSB round trips stay within tolerance", arguments: [
        (255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 136, 0), (18, 52, 86), (250, 250, 250), (1, 2, 3), (200, 30, 180),
    ])
    func roundTrips(r: Int, g: Int, b: Int) {
        let original = ColorValue(red8: r, green8: g, blue8: b)
        let viaHSL = ColorValue(hsl: original.hsl)
        let viaHSB = ColorValue(hsb: original.hsb)
        for other in [viaHSL, viaHSB] {
            #expect(close(other.red, original.red, 1e-9))
            #expect(close(other.green, original.green, 1e-9))
            #expect(close(other.blue, original.blue, 1e-9))
            #expect(other.rgb8 == original.rgb8)
        }
    }

    @Test("Hue 360 is treated as red")
    func hue360() {
        let c = ColorValue(hsb: HSB(hue: 360, saturation: 1, brightness: 1))
        #expect(c.rgb8 == (255, 0, 0))
    }

    @Test("Display P3 conversion round trips and detects out-of-gamut colors")
    func displayP3() {
        let p3Red = ColorValue(displayP3Red: 1, green: 0, blue: 0)
        #expect(!p3Red.isWithinSRGB)
        #expect(p3Red.red > 1)
        let back = p3Red.displayP3
        #expect(close(back.red, 1, 1e-9))
        #expect(close(back.green, 0, 1e-9))
        #expect(close(back.blue, 0, 1e-9))

        // sRGB red expressed in P3 is well known: ≈ (0.9175, 0.2003, 0.1386).
        let srgbRed = ColorValue(red: 1, green: 0, blue: 0).displayP3
        #expect(close(srgbRed.red, 0.9175, 0.001))
        #expect(close(srgbRed.green, 0.2003, 0.001))
        #expect(close(srgbRed.blue, 0.1386, 0.001))
        #expect(ColorValue(red: 1, green: 0, blue: 0).isWithinSRGB)
    }

    @Test("OKLCH matches reference values and round trips")
    func oklch() {
        // Reference: CSS Color 4 sample, #FF0000 ≈ oklch(62.8% 0.2577 29.23)
        let red = ColorValue(red: 1, green: 0, blue: 0).oklch
        #expect(close(red.lightness, 0.628, 0.001))
        #expect(close(red.chroma, 0.2577, 0.001))
        #expect(close(red.hue, 29.23, 0.05))

        let original = ColorValue(red8: 18, green8: 140, blue8: 200)
        let back = ColorValue(oklch: original.oklch)
        #expect(back.rgb8 == original.rgb8)
        #expect(ColorValue.white.oklch.chroma < 1e-4)
    }

    @Test("Alpha is clamped and preserved")
    func alphaHandling() {
        #expect(ColorValue(red: 0, green: 0, blue: 0, alpha: 1.7).alpha == 1)
        #expect(ColorValue(red: 0, green: 0, blue: 0, alpha: -1).alpha == 0)
        let c = ColorValue(red8: 10, green8: 20, blue8: 30, alpha: 0.5)
        #expect(ColorValue(hsl: c.hsl, alpha: c.alpha).alpha == 0.5)
        #expect(c.alpha8 == 128)
        #expect(c.hasTransparency)
        #expect(!ColorValue.white.hasTransparency)
    }

    @Test("Non-finite input never produces invalid components")
    func nonFinite() {
        let c = ColorValue(red: .nan, green: .infinity, blue: 0.5, alpha: .nan)
        #expect(c.red == 0)
        #expect(c.green == 0)
        #expect(c.alpha == 0)
    }
}

@Suite("Editing state")
struct EditStateTests {
    @Test("Hue survives dragging saturation to zero and back")
    func hueIsStable() {
        var state = ColorEditState(color: ColorValue(red8: 255, green8: 136, blue8: 0))
        state.setHSB(HSB(hue: 200, saturation: 0, brightness: 0.8))
        #expect(state.hsb.hue == 200)
        state.setHSB(HSB(hue: 200, saturation: 0.5, brightness: 0.8))
        #expect(close(state.hsb.hue, 200, 1e-9))
        #expect(close(state.color.hsb.hue, 200, 0.01))
    }

    @Test("Brightness zero keeps hue and saturation")
    func brightnessZero() {
        var state = ColorEditState(color: ColorValue(red8: 0, green8: 128, blue8: 255))
        let hue = state.hsb.hue
        state.setHSB(HSB(hue: hue, saturation: 1, brightness: 0))
        state.setColor(state.color) // simulate an external refresh
        #expect(close(state.hsb.hue, hue))
        #expect(state.hsb.saturation == 1)
    }

    @Test("HSL edits keep the HSB hue in sync without drift")
    func crossModel() {
        var state = ColorEditState(color: .neutral)
        state.setHSL(HSL(hue: 123, saturation: 0.4, lightness: 0.5))
        #expect(state.hsl.hue == 123)
        #expect(close(state.hsb.hue, 123, 0.01))
        for _ in 0..<50 { state.setHSL(state.hsl) }
        #expect(state.hsl.hue == 123)
        #expect(close(state.hsl.saturation, 0.4, 1e-12))
    }

    @Test("RGB channel edits change one channel only")
    func rgbEdits() {
        var state = ColorEditState(color: ColorValue(red8: 10, green8: 20, blue8: 30, alpha: 0.25))
        state.setRGB(green: 200)
        #expect(state.color.rgb8 == (10, 200, 30))
        #expect(state.color.alpha == 0.25)
    }
}
