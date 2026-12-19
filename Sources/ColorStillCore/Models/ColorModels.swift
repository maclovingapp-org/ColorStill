import Foundation

/// Hue (degrees, `0..<360`), saturation and lightness (`0...1`).
public struct HSL: Hashable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var lightness: Double

    public init(hue: Double, saturation: Double, lightness: Double) {
        self.hue = ColorMath.clampHue(hue)
        self.saturation = ColorMath.clamp01(saturation)
        self.lightness = ColorMath.clamp01(lightness)
    }
}

/// Hue (degrees, `0..<360`), saturation and brightness/value (`0...1`).
public struct HSB: Hashable, Sendable {
    public var hue: Double
    public var saturation: Double
    public var brightness: Double

    public init(hue: Double, saturation: Double, brightness: Double) {
        self.hue = ColorMath.clampHue(hue)
        self.saturation = ColorMath.clamp01(saturation)
        self.brightness = ColorMath.clamp01(brightness)
    }
}

/// OKLCH: perceptual lightness (`0...1`), chroma, and hue in degrees.
public struct OKLCH: Hashable, Sendable {
    public var lightness: Double
    public var chroma: Double
    public var hue: Double

    public init(lightness: Double, chroma: Double, hue: Double) {
        self.lightness = lightness
        self.chroma = max(0, chroma)
        self.hue = ColorMath.normalizeHue(hue)
    }
}

/// OKLab coordinates.
public struct OKLab: Hashable, Sendable {
    public var l: Double
    public var a: Double
    public var b: Double

    public func distance(to other: OKLab) -> Double {
        let dl = l - other.l, da = a - other.a, db = b - other.b
        return (dl * dl + da * da + db * db).squareRoot()
    }
}

// MARK: - Conversions

extension ColorValue {
    /// HSL of the sRGB-clipped color. Hue is 0 for achromatic colors.
    public var hsl: HSL {
        let c = clamped
        let maxC = max(c.red, c.green, c.blue), minC = min(c.red, c.green, c.blue)
        let l = (maxC + minC) / 2
        let d = maxC - minC
        guard d > 1e-12 else { return HSL(hue: 0, saturation: 0, lightness: l) }
        let s = d / (1 - abs(2 * l - 1))
        return HSL(hue: Self.hue(c, maxC: maxC, delta: d), saturation: s, lightness: l)
    }

    /// HSB/HSV of the sRGB-clipped color. Hue is 0 for achromatic colors.
    public var hsb: HSB {
        let c = clamped
        let maxC = max(c.red, c.green, c.blue), minC = min(c.red, c.green, c.blue)
        let d = maxC - minC
        guard maxC > 1e-12 else { return HSB(hue: 0, saturation: 0, brightness: 0) }
        guard d > 1e-12 else { return HSB(hue: 0, saturation: 0, brightness: maxC) }
        return HSB(hue: Self.hue(c, maxC: maxC, delta: d), saturation: d / maxC, brightness: maxC)
    }

    private static func hue(_ c: ColorValue, maxC: Double, delta d: Double) -> Double {
        var h: Double
        if maxC == c.red {
            h = (c.green - c.blue) / d
            if h < 0 { h += 6 }
        } else if maxC == c.green {
            h = (c.blue - c.red) / d + 2
        } else {
            h = (c.red - c.green) / d + 4
        }
        return h * 60
    }

    public init(hsl: HSL, alpha: Double = 1) {
        let c = (1 - abs(2 * hsl.lightness - 1)) * hsl.saturation
        let m = hsl.lightness - c / 2
        let rgb = Self.sector(hue: hsl.hue, chroma: c)
        self.init(red: rgb.0 + m, green: rgb.1 + m, blue: rgb.2 + m, alpha: alpha)
        self = self.clamped
    }

    public init(hsb: HSB, alpha: Double = 1) {
        let c = hsb.brightness * hsb.saturation
        let m = hsb.brightness - c
        let rgb = Self.sector(hue: hsb.hue, chroma: c)
        self.init(red: rgb.0 + m, green: rgb.1 + m, blue: rgb.2 + m, alpha: alpha)
        self = self.clamped
    }

    private static func sector(hue: Double, chroma c: Double) -> (Double, Double, Double) {
        let hp = ColorMath.normalizeHue(hue) / 60
        let x = c * (1 - abs(hp.truncatingRemainder(dividingBy: 2) - 1))
        switch hp {
        case ..<1: return (c, x, 0)
        case ..<2: return (x, c, 0)
        case ..<3: return (0, c, x)
        case ..<4: return (0, x, c)
        case ..<5: return (x, 0, c)
        default: return (c, 0, x)
        }
    }

    // MARK: OKLab / OKLCH (Björn Ottosson). Uses extended sRGB so wide-gamut colors stay exact.

    public var oklab: OKLab {
        let r = ColorMath.linearize(red), g = ColorMath.linearize(green), b = ColorMath.linearize(blue)
        let l = 0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b
        let m = 0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b
        let s = 0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b
        let l_ = cbrt(l), m_ = cbrt(m), s_ = cbrt(s)
        return OKLab(
            l: 0.2104542553 * l_ + 0.7936177850 * m_ - 0.0040720468 * s_,
            a: 1.9779984951 * l_ - 2.4285922050 * m_ + 0.4505937099 * s_,
            b: 0.0259040371 * l_ + 0.7827717662 * m_ - 0.8086757660 * s_
        )
    }

    public init(oklab: OKLab, alpha: Double = 1) {
        let l_ = oklab.l + 0.3963377774 * oklab.a + 0.2158037573 * oklab.b
        let m_ = oklab.l - 0.1055613458 * oklab.a - 0.0638541728 * oklab.b
        let s_ = oklab.l - 0.0894841775 * oklab.a - 1.2914855480 * oklab.b
        let l = l_ * l_ * l_, m = m_ * m_ * m_, s = s_ * s_ * s_
        let r = 4.0767416621 * l - 3.3077115913 * m + 0.2309699292 * s
        let g = -1.2684380046 * l + 2.6097574011 * m - 0.3413193965 * s
        let b = -0.0041960863 * l - 0.7034186147 * m + 1.7076147010 * s
        self.init(red: ColorMath.encode(r), green: ColorMath.encode(g), blue: ColorMath.encode(b), alpha: alpha)
    }

    public var oklch: OKLCH {
        let lab = oklab
        let c = (lab.a * lab.a + lab.b * lab.b).squareRoot()
        let h = c < 1e-6 ? 0 : atan2(lab.b, lab.a) * 180 / .pi
        return OKLCH(lightness: lab.l, chroma: c, hue: h)
    }

    public init(oklch: OKLCH, alpha: Double = 1) {
        let rad = oklch.hue * .pi / 180
        self.init(oklab: OKLab(l: oklch.lightness, a: oklch.chroma * cos(rad), b: oklch.chroma * sin(rad)), alpha: alpha)
    }
}
