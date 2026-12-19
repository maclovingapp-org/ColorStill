import Foundation

/// Produces every textual representation of a color. All rounding lives here so values
/// displayed in the interface always match what is copied.
public struct ColorFormatter: Sendable {
    public var options: FormatOptions

    public init(options: FormatOptions = .standard) {
        self.options = options
    }

    public func string(for color: ColorValue, format: ColorFormat) -> String {
        switch format {
        case .hex: hex(color)
        case .rgb: rgb(color)
        case .hsl: hsl(color)
        case .hsb: hsb(color)
        case .cssRGB: cssRGB(color)
        case .cssHSL: cssHSL(color)
        case .cssOKLCH: cssOKLCH(color)
        case .cssDisplayP3: cssDisplayP3(color)
        case .swiftUI: swiftUI(color)
        case .appKit: appKit(color)
        }
    }

    private func includesAlpha(_ color: ColorValue) -> Bool {
        options.alphaMode.includesAlpha(for: color)
    }

    /// Alpha as a short decimal (`0.5`, `0.125`, `1`).
    static func alphaText(_ a: Double) -> String { NumberText.trimmed(a, places: 3) }

    static func percent(_ v: Double) -> String { NumberText.integer(v * 100) + "%" }

    /// Rounded hue in whole degrees, wrapping 360 to 0.
    static func hueText(_ h: Double) -> String {
        let r = Int(h.rounded(.toNearestOrAwayFromZero))
        return String(r >= 360 ? r - 360 : r)
    }

    // MARK: HEX

    public func hex(_ color: ColorValue, forceAlpha: Bool? = nil) -> String {
        let c = color.rgb8
        var digits = String(format: "%02X%02X%02X", c.red, c.green, c.blue)
        if forceAlpha ?? includesAlpha(color) {
            digits += String(format: "%02X", color.alpha8)
        }
        if !options.uppercaseHex { digits = digits.lowercased() }
        return (options.hexIncludesHash ? "#" : "") + digits
    }

    // MARK: Plain component lists

    public func rgb(_ color: ColorValue) -> String {
        let c = color.rgb8
        var text = "\(c.red), \(c.green), \(c.blue)"
        if includesAlpha(color) { text += ", " + Self.alphaText(color.alpha) }
        return text
    }

    public func hsl(_ color: ColorValue) -> String {
        let v = color.hsl
        var text = "\(Self.hueText(v.hue))°, \(Self.percent(v.saturation)), \(Self.percent(v.lightness))"
        if includesAlpha(color) { text += ", " + Self.alphaText(color.alpha) }
        return text
    }

    public func hsb(_ color: ColorValue) -> String {
        let v = color.hsb
        var text = "\(Self.hueText(v.hue))°, \(Self.percent(v.saturation)), \(Self.percent(v.brightness))"
        if includesAlpha(color) { text += ", " + Self.alphaText(color.alpha) }
        return text
    }

    // MARK: CSS

    public func cssRGB(_ color: ColorValue) -> String {
        let c = color.rgb8
        if includesAlpha(color) {
            return "rgba(\(c.red), \(c.green), \(c.blue), \(Self.alphaText(color.alpha)))"
        }
        return "rgb(\(c.red), \(c.green), \(c.blue))"
    }

    public func cssHSL(_ color: ColorValue) -> String {
        let v = color.hsl
        let body = "\(Self.hueText(v.hue)), \(Self.percent(v.saturation)), \(Self.percent(v.lightness))"
        if includesAlpha(color) {
            return "hsla(\(body), \(Self.alphaText(color.alpha)))"
        }
        return "hsl(\(body))"
    }

    public func cssOKLCH(_ color: ColorValue) -> String {
        let v = color.oklch
        let chroma = v.chroma < 0.0005 ? 0 : v.chroma
        let hue = chroma == 0 ? 0 : v.hue
        var body = "\(NumberText.trimmed(v.lightness * 100, places: 1))% \(NumberText.trimmed(chroma, places: 3)) \(NumberText.trimmed(hue, places: 1))"
        if includesAlpha(color) { body += " / \(Self.alphaText(color.alpha))" }
        return "oklch(\(body))"
    }

    public func cssDisplayP3(_ color: ColorValue) -> String {
        let p3 = color.displayP3
        var body = "display-p3 \(NumberText.trimmed(p3.red, places: 4)) \(NumberText.trimmed(p3.green, places: 4)) \(NumberText.trimmed(p3.blue, places: 4))"
        if includesAlpha(color) { body += " / \(Self.alphaText(color.alpha))" }
        return "color(\(body))"
    }

    // MARK: Code

    /// SwiftUI initializer. Uses the Display P3 initializer when the color is outside sRGB so no precision is lost.
    public func swiftUI(_ color: ColorValue) -> String {
        let opacity = includesAlpha(color) ? ", opacity: \(NumberText.fixed(color.alpha, places: 3))" : ""
        if color.isWithinSRGB {
            let c = color.clamped
            return "Color(red: \(Self.component(c.red)), green: \(Self.component(c.green)), blue: \(Self.component(c.blue))\(opacity))"
        }
        let p3 = color.displayP3
        return "Color(.displayP3, red: \(Self.component(p3.red)), green: \(Self.component(p3.green)), blue: \(Self.component(p3.blue))\(opacity))"
    }

    /// AppKit initializer. `alpha:` is required by the API, so it is always written.
    public func appKit(_ color: ColorValue) -> String {
        let alpha = NumberText.fixed(color.alpha, places: 3)
        if color.isWithinSRGB {
            let c = color.clamped
            return "NSColor(srgbRed: \(Self.component(c.red)), green: \(Self.component(c.green)), blue: \(Self.component(c.blue)), alpha: \(alpha))"
        }
        let p3 = color.displayP3
        return "NSColor(displayP3Red: \(Self.component(p3.red)), green: \(Self.component(p3.green)), blue: \(Self.component(p3.blue)), alpha: \(alpha))"
    }

    static func component(_ v: Double) -> String { NumberText.fixed(ColorMath.clamp01(v), places: 3) }
}
