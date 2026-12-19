import Foundation

/// The canonical color value used throughout the app.
///
/// Components are stored as *extended* sRGB: in-gamut colors have components in `0...1`,
/// while wide-gamut colors (for example a Display P3 sample) may fall slightly outside that range.
/// Keeping the extended value lets the app report exact Display P3 values instead of silently clipping.
public struct ColorValue: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    /// Tolerance used when deciding whether a color sits inside the sRGB gamut.
    public static let gamutTolerance = 0.0015

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1) {
        self.red = red.isFinite ? red : 0
        self.green = green.isFinite ? green : 0
        self.blue = blue.isFinite ? blue : 0
        self.alpha = ColorMath.clamp01(alpha)
    }

    /// Creates a color from 8-bit sRGB channels.
    public init(red8: Int, green8: Int, blue8: Int, alpha: Double = 1) {
        self.init(
            red: Double(min(max(red8, 0), 255)) / 255,
            green: Double(min(max(green8, 0), 255)) / 255,
            blue: Double(min(max(blue8, 0), 255)) / 255,
            alpha: alpha
        )
    }

    /// Creates a color from Display P3 components (`0...1` in P3 encoding).
    public init(displayP3Red r: Double, green g: Double, blue b: Double, alpha: Double = 1) {
        let linear = ColorMath.p3ToSRGB.apply((ColorMath.linearize(r), ColorMath.linearize(g), ColorMath.linearize(b)))
        self.init(red: ColorMath.encode(linear.0), green: ColorMath.encode(linear.1), blue: ColorMath.encode(linear.2), alpha: alpha)
    }

    public static let white = ColorValue(red: 1, green: 1, blue: 1)
    public static let black = ColorValue(red: 0, green: 0, blue: 0)
    public static let neutral = ColorValue(red8: 128, green8: 128, blue8: 128)

    // MARK: Gamut

    public var isWithinSRGB: Bool {
        let lo = -Self.gamutTolerance, hi = 1 + Self.gamutTolerance
        return [red, green, blue].allSatisfy { $0 >= lo && $0 <= hi }
    }

    /// The color clipped to the sRGB gamut.
    public var clamped: ColorValue {
        ColorValue(red: ColorMath.clamp01(red), green: ColorMath.clamp01(green), blue: ColorMath.clamp01(blue), alpha: alpha)
    }

    /// Returns the clamped color if it is effectively in gamut (removes floating-point noise from samples).
    public var normalized: ColorValue { isWithinSRGB ? clamped : self }

    public var opaque: ColorValue { ColorValue(red: red, green: green, blue: blue, alpha: 1) }

    public func withAlpha(_ alpha: Double) -> ColorValue {
        ColorValue(red: red, green: green, blue: blue, alpha: alpha)
    }

    /// Display P3 components (gamma encoded). Always representable for sRGB and P3 sources.
    public var displayP3: RGBTriple {
        let linear = ColorMath.srgbToP3.apply((ColorMath.linearize(red), ColorMath.linearize(green), ColorMath.linearize(blue)))
        return RGBTriple(red: ColorMath.encode(linear.0), green: ColorMath.encode(linear.1), blue: ColorMath.encode(linear.2))
    }

    // MARK: Quantized access

    /// 8-bit sRGB channels of the clipped color.
    public var rgb8: (red: Int, green: Int, blue: Int) {
        let c = clamped
        return (Self.to8(c.red), Self.to8(c.green), Self.to8(c.blue))
    }

    public var alpha8: Int { Self.to8(alpha) }

    /// True when alpha is visibly below fully opaque at 8-bit precision.
    public var hasTransparency: Bool { alpha8 < 255 }

    static func to8(_ v: Double) -> Int { Int((ColorMath.clamp01(v) * 255).rounded(.toNearestOrAwayFromZero)) }

    /// A stable identity for deduplication: 8-bit sRGB + alpha, plus a marker for wide-gamut colors.
    public var key: ColorKey {
        let c = rgb8
        return ColorKey(red: c.red, green: c.green, blue: c.blue, alpha: alpha8, wideGamut: !isWithinSRGB)
    }
}

public struct ColorKey: Hashable, Sendable, Codable {
    public var red: Int
    public var green: Int
    public var blue: Int
    public var alpha: Int
    public var wideGamut: Bool
}

public struct RGBTriple: Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
}
