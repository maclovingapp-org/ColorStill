import Foundation

public enum ColorParseError: Error, Equatable, Sendable {
    case empty
    case unrecognized
    case outOfRange(String)

    /// Short, calm message suitable for inline validation.
    public var message: String {
        switch self {
        case .empty: "Enter a color value."
        case .unrecognized: "Not a recognized color. Try #FF8800, rgb(255 136 0) or hsl(32 100% 50%)."
        case .outOfRange(let detail): detail
        }
    }
}

/// Parses common color notations: HEX (3, 4, 6, 8 digits, optional `#` or `0x`), `rgb()`/`rgba()`,
/// `hsl()`/`hsla()`, `hsb()`/`hsv()`, `oklch()`, `color(srgb|display-p3 …)`, CSS named colors,
/// and bare component lists such as `255, 136, 0` or `32°, 100%, 50%`.
public enum ColorParser {
    /// Longer than any color notation. ⌘V parses whatever is on the clipboard, on the main thread.
    static let maxInputLength = 1_024

    public static func parse(_ input: String) throws(ColorParseError) -> ColorValue {
        guard input.utf8.prefix(maxInputLength + 1).count <= maxInputLength else { throw .unrecognized }
        var text = input.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        while text.hasSuffix(";") { text.removeLast() }
        text = text.trimmingCharacters(in: .whitespaces)
        // Strip matching quotes from pasted code snippets.
        if text.count >= 2, let first = text.first, first == text.last, first == "\"" || first == "'" {
            text = String(text.dropFirst().dropLast()).trimmingCharacters(in: .whitespaces)
        }
        guard !text.isEmpty else { throw .empty }

        if text == "transparent" { return ColorValue(red: 0, green: 0, blue: 0, alpha: 0) }
        if let named = CSSNamedColors.lookup[text] { return CSSNamedColors.color(named) }
        if let hex = parseHex(text) { return hex }

        if let open = text.firstIndex(of: "("), text.hasSuffix(")") {
            let name = text[..<open].trimmingCharacters(in: .whitespaces)
            let inner = String(text[text.index(after: open)..<text.index(before: text.endIndex)])
            let tokens = tokenize(inner)
            switch name {
            case "rgb", "rgba": return try parseRGB(tokens)
            case "hsl", "hsla": return try parseHSL(tokens)
            case "hsb", "hsv", "hsba", "hsva": return try parseHSB(tokens)
            case "oklch": return try parseOKLCH(tokens)
            case "color": return try parseColorFunction(tokens)
            default: throw .unrecognized
            }
        }

        // Bare lists: "255, 136, 0" (RGB) or "32°, 100%, 50%" (HSL).
        let tokens = tokenize(text)
        guard tokens.count == 3 || tokens.count == 4 else { throw .unrecognized }
        guard tokens.allSatisfy({ Token($0) != nil }) else { throw .unrecognized }
        if let first = Token(tokens[0]), first.unit == .degrees || first.unit == .turn || first.unit == .radians {
            return try parseHSL(tokens)
        }
        return try parseRGB(tokens)
    }

    // MARK: HEX

    static func parseHex(_ text: String) -> ColorValue? {
        var digits = Substring(text)
        if digits.hasPrefix("#") { digits = digits.dropFirst() } else if digits.hasPrefix("0x") { digits = digits.dropFirst(2) }
        guard [3, 4, 6, 8].contains(digits.count), digits.allSatisfy(\.isHexDigit) else { return nil }
        var expanded = String(digits)
        if digits.count <= 4 { expanded = digits.map { "\($0)\($0)" }.joined() }
        guard let value = UInt64(expanded, radix: 16) else { return nil }
        if expanded.count == 8 {
            return ColorValue(
                red8: Int((value >> 24) & 0xFF), green8: Int((value >> 16) & 0xFF), blue8: Int((value >> 8) & 0xFF),
                alpha: Double(value & 0xFF) / 255
            )
        }
        return ColorValue(red8: Int((value >> 16) & 0xFF), green8: Int((value >> 8) & 0xFF), blue8: Int(value & 0xFF))
    }

    // MARK: Tokens

    enum Unit { case none, percent, degrees, turn, radians }

    struct Token {
        var value: Double
        var unit: Unit

        init?(_ raw: String) {
            var s = raw
            var unit = Unit.none
            for (suffix, u) in [("%", Unit.percent), ("°", .degrees), ("deg", .degrees), ("turn", .turn), ("rad", .radians)] where s.hasSuffix(suffix) {
                s.removeLast(suffix.count)
                unit = u
                break
            }
            guard let v = Double(s), v.isFinite else { return nil }
            value = v
            self.unit = unit
        }
    }

    /// Splits on commas, whitespace and `/`, keeping order (alpha is always the 4th value).
    static func tokenize(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == "/" || $0.isWhitespace }).map(String.init)
    }

    private static func tokens(_ raw: [String], count: ClosedRange<Int>) throws(ColorParseError) -> [Token] {
        guard count.contains(raw.count) else { throw .unrecognized }
        var out: [Token] = []
        for r in raw {
            guard let t = Token(r) else { throw .unrecognized }
            out.append(t)
        }
        return out
    }

    private static func alpha(_ tokens: [Token]) throws(ColorParseError) -> Double {
        guard tokens.count == 4 else { return 1 }
        let t = tokens[3]
        let v = t.unit == .percent ? t.value / 100 : t.value
        guard t.unit == .none || t.unit == .percent, (0...1).contains(v) else {
            throw .outOfRange("Alpha must be between 0 and 1 (or 0–100%).")
        }
        return v
    }

    private static func hue(_ t: Token) throws(ColorParseError) -> Double {
        switch t.unit {
        case .none, .degrees: return t.value
        case .turn: return t.value * 360
        case .radians: return t.value * 180 / .pi
        case .percent: throw .unrecognized
        }
    }

    /// Accepts `50%` or a bare `50` for saturation/lightness style percentages.
    private static func percentage(_ t: Token, name: String) throws(ColorParseError) -> Double {
        guard t.unit == .percent || t.unit == .none else { throw .unrecognized }
        guard (0...100).contains(t.value) else { throw .outOfRange("\(name) must be between 0% and 100%.") }
        return t.value / 100
    }

    // MARK: Functions

    private static func parseRGB(_ raw: [String]) throws(ColorParseError) -> ColorValue {
        let t = try tokens(raw, count: 3...4)
        var c: [Double] = []
        for token in t.prefix(3) {
            switch token.unit {
            case .percent:
                guard (0...100).contains(token.value) else { throw .outOfRange("RGB percentages must be between 0% and 100%.") }
                c.append(token.value / 100)
            case .none:
                guard (0...255).contains(token.value) else { throw .outOfRange("RGB values must be between 0 and 255.") }
                c.append(token.value / 255)
            default:
                throw .unrecognized
            }
        }
        return ColorValue(red: c[0], green: c[1], blue: c[2], alpha: try alpha(t))
    }

    private static func parseHSL(_ raw: [String]) throws(ColorParseError) -> ColorValue {
        let t = try tokens(raw, count: 3...4)
        let hsl = HSL(hue: try hue(t[0]), saturation: try percentage(t[1], name: "Saturation"), lightness: try percentage(t[2], name: "Lightness"))
        return ColorValue(hsl: hsl, alpha: try alpha(t))
    }

    private static func parseHSB(_ raw: [String]) throws(ColorParseError) -> ColorValue {
        let t = try tokens(raw, count: 3...4)
        let hsb = HSB(hue: try hue(t[0]), saturation: try percentage(t[1], name: "Saturation"), brightness: try percentage(t[2], name: "Brightness"))
        return ColorValue(hsb: hsb, alpha: try alpha(t))
    }

    private static func parseOKLCH(_ raw: [String]) throws(ColorParseError) -> ColorValue {
        let t = try tokens(raw, count: 3...4)
        let l: Double
        switch t[0].unit {
        case .percent: l = t[0].value / 100
        case .none: l = t[0].value
        default: throw .unrecognized
        }
        guard (0...1).contains(l) else { throw .outOfRange("OKLCH lightness must be between 0 and 1 (or 0–100%).") }
        let chroma: Double
        switch t[1].unit {
        case .percent: chroma = t[1].value / 100 * 0.4
        case .none: chroma = t[1].value
        default: throw .unrecognized
        }
        guard chroma >= 0, chroma <= 0.5 else { throw .outOfRange("OKLCH chroma must be between 0 and 0.5.") }
        return ColorValue(oklch: OKLCH(lightness: l, chroma: chroma, hue: try hue(t[2])), alpha: try alpha(t)).normalized
    }

    private static func parseColorFunction(_ raw: [String]) throws(ColorParseError) -> ColorValue {
        guard let space = raw.first else { throw .unrecognized }
        let t = try tokens(Array(raw.dropFirst()), count: 3...4)
        var c: [Double] = []
        for token in t.prefix(3) {
            let v: Double
            switch token.unit {
            case .percent: v = token.value / 100
            case .none: v = token.value
            default: throw .unrecognized
            }
            guard (0...1).contains(v) else { throw .outOfRange("color() components must be between 0 and 1.") }
            c.append(v)
        }
        let a = try alpha(t)
        switch space {
        case "srgb": return ColorValue(red: c[0], green: c[1], blue: c[2], alpha: a)
        case "display-p3": return ColorValue(displayP3Red: c[0], green: c[1], blue: c[2], alpha: a).normalized
        default: throw .unrecognized
        }
    }
}
