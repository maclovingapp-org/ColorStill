import Foundation

/// Produces a short human description ("Muted Teal", "Near Black") and the closest CSS named color.
public enum ColorNamer {
    public static func describe(_ color: ColorValue) -> String {
        let lch = color.opaque.oklch
        let l = lch.lightness, c = lch.chroma

        if c < 0.025 {
            switch l {
            case ..<0.2: return "Near Black"
            case ..<0.35: return "Charcoal"
            case ..<0.55: return "Dark Gray"
            case ..<0.72: return "Gray"
            case ..<0.88: return "Light Gray"
            case ..<0.985: return "Off White"
            default: return "White"
            }
        }

        var family = hueFamily(lch.hue)
        if family == "Red", l > 0.66, lch.hue > 26 { family = "Coral" }
        // Low-lightness warm hues read as browns and olives rather than dark oranges and yellows.
        if l < 0.56, c < 0.15, ["Orange", "Amber", "Red", "Coral"].contains(family) { family = "Brown" }
        if l < 0.68, ["Yellow", "Lime"].contains(family) { family = "Olive" }

        if c < 0.06 {
            let tone = l < 0.4 ? "Dark " : (l > 0.8 ? "Light " : "")
            return family == "Brown" || family == "Olive" ? "\(tone)Grayish \(family)" : "\(tone)\(family) Gray"
        }

        var modifiers: [String] = []
        switch l {
        case 0.9...: modifiers.append("Pale")
        case 0.76..<0.9: modifiers.append("Light")
        case ..<0.3: modifiers.append("Deep")
        case ..<0.45: modifiers.append("Dark")
        default: break
        }
        if c >= 0.19 && modifiers.isEmpty {
            modifiers.append("Vivid")
        } else if c < 0.1 {
            modifiers.append("Muted")
        }
        return (modifiers + [family]).joined(separator: " ")
    }

    static func hueFamily(_ h: Double) -> String {
        switch h {
        case 12..<24: "Crimson"
        case 24..<42: "Red"
        case 42..<70: "Orange"
        case 70..<95: "Amber"
        case 95..<118: "Yellow"
        case 118..<135: "Lime"
        case 135..<168: "Green"
        case 168..<190: "Teal"
        case 190..<220: "Cyan"
        case 220..<245: "Azure"
        case 245..<272: "Blue"
        case 272..<292: "Indigo"
        case 292..<316: "Violet"
        case 316..<340: "Magenta"
        case 340..<356: "Pink"
        default: "Rose"
        }
    }

    public struct NamedMatch: Hashable, Sendable {
        public let name: String
        /// OKLab distance; below ~0.02 is visually indistinguishable.
        public let distance: Double
        public var isExact: Bool { distance < 0.004 }
    }

    /// The CSS named color closest to `color` in OKLab.
    public static func nearestCSSName(_ color: ColorValue) -> NamedMatch {
        let lab = color.opaque.oklab
        var best = (name: "black", distance: Double.infinity)
        for entry in CSSNamedColors.labs {
            let d = entry.lab.distance(to: lab)
            if d < best.distance { best = (entry.name, d) }
        }
        return NamedMatch(name: best.name, distance: best.distance)
    }
}
