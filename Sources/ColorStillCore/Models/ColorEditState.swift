import Foundation

/// The single source of truth for interactive editing.
///
/// Hue and saturation are undefined for grays (and saturation for black/white in HSL), so a naive
/// RGB → HSB → RGB loop would snap the hue slider back to 0 while dragging. This type keeps the
/// user's last hue/saturation whenever the derived value is degenerate, so every control stays
/// stable and no value drifts.
public struct ColorEditState: Hashable, Sendable {
    public private(set) var color: ColorValue
    public private(set) var hsb: HSB
    public private(set) var hsl: HSL

    public init(color: ColorValue) {
        self.color = color
        self.hsb = color.hsb
        self.hsl = color.hsl
    }

    /// Replaces the color from an external source (sampling, paste, HEX, RGB edit, restore).
    public mutating func setColor(_ newColor: ColorValue) {
        color = newColor
        hsb = Self.stabilized(newColor.hsb, previous: hsb)
        hsl = Self.stabilized(newColor.hsl, previous: hsl)
    }

    public mutating func setHSB(_ value: HSB) {
        hsb = value
        color = ColorValue(hsb: value, alpha: color.alpha)
        hsl = Self.stabilized(color.hsl, previous: hsl, preferredHue: value.hue)
    }

    public mutating func setHSL(_ value: HSL) {
        hsl = value
        color = ColorValue(hsl: value, alpha: color.alpha)
        hsb = Self.stabilized(color.hsb, previous: hsb, preferredHue: value.hue)
    }

    public mutating func setAlpha(_ alpha: Double) {
        color = color.withAlpha(alpha)
    }

    /// Sets one 8-bit-scaled RGB channel (0...255) on the clipped color.
    public mutating func setRGB(red: Double? = nil, green: Double? = nil, blue: Double? = nil) {
        let c = color.clamped
        setColor(ColorValue(
            red: (red.map { $0 / 255 } ?? c.red),
            green: (green.map { $0 / 255 } ?? c.green),
            blue: (blue.map { $0 / 255 } ?? c.blue),
            alpha: c.alpha
        ).clamped)
    }

    // MARK: Stabilization

    static func stabilized(_ derived: HSB, previous: HSB, preferredHue: Double? = nil) -> HSB {
        var out = derived
        if derived.brightness < 1e-9 {
            out.saturation = previous.saturation
            out.hue = preferredHue ?? previous.hue
        } else if derived.saturation < 1e-9 {
            out.hue = preferredHue ?? previous.hue
        } else if let preferredHue, abs(derived.hue - preferredHue) < 0.5 || abs(abs(derived.hue - preferredHue) - 360) < 0.5 {
            out.hue = preferredHue
        }
        return out
    }

    static func stabilized(_ derived: HSL, previous: HSL, preferredHue: Double? = nil) -> HSL {
        var out = derived
        if derived.lightness < 1e-9 || derived.lightness > 1 - 1e-9 {
            out.saturation = previous.saturation
            out.hue = preferredHue ?? previous.hue
        } else if derived.saturation < 1e-9 {
            out.hue = preferredHue ?? previous.hue
        } else if let preferredHue, abs(derived.hue - preferredHue) < 0.5 || abs(abs(derived.hue - preferredHue) - 360) < 0.5 {
            out.hue = preferredHue
        }
        return out
    }
}
