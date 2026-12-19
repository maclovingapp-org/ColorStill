import Foundation

/// WCAG 2.x success criteria for text contrast (1.4.3 Minimum and 1.4.6 Enhanced).
public enum WCAGCriterion: String, CaseIterable, Identifiable, Sendable {
    case aaNormal
    case aaLarge
    case aaaNormal
    case aaaLarge

    public var id: String { rawValue }

    public var threshold: Double {
        switch self {
        case .aaNormal: 4.5
        case .aaLarge: 3
        case .aaaNormal: 7
        case .aaaLarge: 4.5
        }
    }

    public var level: String {
        switch self {
        case .aaNormal, .aaLarge: "AA"
        case .aaaNormal, .aaaLarge: "AAA"
        }
    }

    public var textSize: String {
        switch self {
        case .aaNormal, .aaaNormal: "Normal text"
        case .aaLarge, .aaaLarge: "Large text"
        }
    }
}

public struct ContrastResult: Hashable, Sendable {
    /// The exact ratio in `1...21`.
    public let ratio: Double

    public func passes(_ criterion: WCAGCriterion) -> Bool { ratio >= criterion.threshold }

    /// The ratio truncated (never rounded up) to two decimals, so a failing 4.499 never displays as 4.50.
    public var displayRatio: String {
        let truncated = (ratio * 100).rounded(.down) / 100
        return NumberText.trimmed(truncated, places: 2) + ":1"
    }
}

public enum Contrast {
    /// WCAG relative luminance of the sRGB-clipped color (alpha ignored).
    public static func relativeLuminance(_ color: ColorValue) -> Double {
        let c = color.clamped
        return 0.2126 * ColorMath.linearize(c.red) + 0.7152 * ColorMath.linearize(c.green) + 0.0722 * ColorMath.linearize(c.blue)
    }

    /// Contrast ratio between two opaque colors, independent of order.
    public static func ratio(_ a: ColorValue, _ b: ColorValue) -> Double {
        let la = relativeLuminance(a), lb = relativeLuminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// Source-over compositing in gamma-encoded sRGB, matching how browsers blend CSS colors.
    public static func composite(_ top: ColorValue, over bottom: ColorValue) -> ColorValue {
        let t = top.clamped, b = bottom.clamped
        let a = t.alpha + b.alpha * (1 - t.alpha)
        guard a > 0 else { return ColorValue(red: 0, green: 0, blue: 0, alpha: 0) }
        func mix(_ x: Double, _ y: Double) -> Double { (x * t.alpha + y * b.alpha * (1 - t.alpha)) / a }
        return ColorValue(red: mix(t.red, b.red), green: mix(t.green, b.green), blue: mix(t.blue, b.blue), alpha: a)
    }

    /// Evaluates text in `foreground` over `background`. A translucent background is first placed on white,
    /// then a translucent foreground is composited over the result.
    public static func evaluate(foreground: ColorValue, background: ColorValue) -> ContrastResult {
        let base = composite(background, over: .white).opaque
        let text = composite(foreground, over: base).opaque
        return ContrastResult(ratio: ratio(text, base))
    }

    /// Whether black or white text reads better on `background`.
    public static func prefersDarkText(on background: ColorValue) -> Bool {
        let base = composite(background, over: .white).opaque
        return ratio(.black, base) >= ratio(.white, base)
    }
}
