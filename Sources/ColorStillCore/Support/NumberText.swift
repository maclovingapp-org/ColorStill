import Foundation

/// Locale-independent number formatting. Output always uses `.` as the decimal separator
/// and never groups digits, so copied values are valid in code and CSS regardless of region settings.
public enum NumberText {
    /// Formats `value` with exactly `places` fractional digits (half away from zero).
    public static func fixed(_ value: Double, places: Int) -> String {
        render(value, places: places, trimZeros: false)
    }

    /// Formats `value` with up to `places` fractional digits, dropping trailing zeros.
    public static func trimmed(_ value: Double, places: Int) -> String {
        render(value, places: places, trimZeros: true)
    }

    /// Formats `value` rounded to the nearest integer.
    public static func integer(_ value: Double) -> String {
        render(value, places: 0, trimZeros: true)
    }

    private static func render(_ value: Double, places: Int, trimZeros: Bool) -> String {
        guard value.isFinite else { return "0" }
        let places = max(0, min(places, 9))
        var power: Int64 = 1
        for _ in 0..<places { power *= 10 }
        let scaled = (value * Double(power)).rounded(.toNearestOrAwayFromZero)
        guard abs(scaled) < 9e15 else { return "0" }
        let n = Int64(scaled)
        if n == 0 {
            return places == 0 || trimZeros ? "0" : "0." + String(repeating: "0", count: places)
        }
        let negative = n < 0
        let magnitude = negative ? -n : n
        let whole = magnitude / power
        var text = String(whole)
        if places > 0 {
            var fraction = String(magnitude % power)
            fraction = String(repeating: "0", count: places - fraction.count) + fraction
            if trimZeros {
                while fraction.hasSuffix("0") { fraction.removeLast() }
            }
            if !fraction.isEmpty { text += "." + fraction }
        }
        return negative ? "-" + text : text
    }

    /// Parses a user-entered number. Accepts `.` or a single `,` as the decimal separator.
    public static func parse(_ text: String) -> Double? {
        var t = text.trimmingCharacters(in: .whitespaces)
        if t.contains(",") && !t.contains(".") && t.filter({ $0 == "," }).count == 1 {
            t = t.replacingOccurrences(of: ",", with: ".")
        }
        guard !t.isEmpty,
              t.allSatisfy({ $0.isASCII && ($0.isNumber || $0 == "." || $0 == "-" || $0 == "+" || $0 == "e" || $0 == "E") }),
              let v = Double(t), v.isFinite else { return nil }
        return v
    }
}
