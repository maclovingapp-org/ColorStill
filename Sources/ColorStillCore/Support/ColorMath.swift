import Foundation

/// Low-level color math shared by the conversion code. Everything here is pure and deterministic.
enum ColorMath {
    // MARK: Transfer functions (sRGB and Display P3 share the same curve)

    /// Converts a gamma-encoded component to linear light. Sign-preserving so extended values survive.
    static func linearize(_ v: Double) -> Double {
        let a = abs(v)
        let linear = a <= 0.04045 ? a / 12.92 : pow((a + 0.055) / 1.055, 2.4)
        return v < 0 ? -linear : linear
    }

    /// Converts a linear-light component back to the gamma-encoded form. Sign-preserving.
    static func encode(_ v: Double) -> Double {
        let a = abs(v)
        let encoded = a <= 0.0031308 ? a * 12.92 : 1.055 * pow(a, 1 / 2.4) - 0.055
        return v < 0 ? -encoded : encoded
    }

    // MARK: Gamut matrices

    /// Linear sRGB → XYZ (D65).
    static let srgbToXYZ = Matrix3(
        0.41239079926595950, 0.35758433938387800, 0.18048078840183430,
        0.21263900587151036, 0.71516867876775600, 0.07219231536073371,
        0.01933081871559185, 0.11919477979462599, 0.95053215224966060
    )

    /// Linear Display P3 → XYZ (D65).
    static let p3ToXYZ = Matrix3(
        0.48657094864821620, 0.26566769316909306, 0.19821728523436250,
        0.22897456406974880, 0.69173852183650640, 0.07928691409374500,
        0.00000000000000000, 0.04511338185890264, 1.04394436890097600
    )

    static let srgbToP3: Matrix3 = p3ToXYZ.inverse * srgbToXYZ
    static let p3ToSRGB: Matrix3 = srgbToXYZ.inverse * p3ToXYZ

    // MARK: Utilities

    static func clamp01(_ v: Double) -> Double {
        guard v.isFinite else { return 0 }
        return min(max(v, 0), 1)
    }

    /// Keeps a hue in `0...360` (360 is allowed so slider ends stay put); wraps anything else.
    static func clampHue(_ h: Double) -> Double {
        guard h.isFinite else { return 0 }
        return (0...360).contains(h) ? h : normalizeHue(h)
    }

    /// Normalizes an angle in degrees into `0..<360`.
    static func normalizeHue(_ h: Double) -> Double {
        guard h.isFinite else { return 0 }
        let r = h.truncatingRemainder(dividingBy: 360)
        let n = r < 0 ? r + 360 : r
        return n >= 360 ? 0 : n
    }
}

/// A minimal row-major 3×3 matrix.
struct Matrix3: Sendable {
    var m: [Double]

    init(_ a: Double, _ b: Double, _ c: Double,
         _ d: Double, _ e: Double, _ f: Double,
         _ g: Double, _ h: Double, _ i: Double) {
        m = [a, b, c, d, e, f, g, h, i]
    }

    init(values: [Double]) { m = values }

    func apply(_ v: (Double, Double, Double)) -> (Double, Double, Double) {
        (
            m[0] * v.0 + m[1] * v.1 + m[2] * v.2,
            m[3] * v.0 + m[4] * v.1 + m[5] * v.2,
            m[6] * v.0 + m[7] * v.1 + m[8] * v.2
        )
    }

    static func * (l: Matrix3, r: Matrix3) -> Matrix3 {
        var out = [Double](repeating: 0, count: 9)
        for row in 0..<3 {
            for col in 0..<3 {
                var sum = 0.0
                for k in 0..<3 { sum += l.m[row * 3 + k] * r.m[k * 3 + col] }
                out[row * 3 + col] = sum
            }
        }
        return Matrix3(values: out)
    }

    var inverse: Matrix3 {
        let a = m[0], b = m[1], c = m[2], d = m[3], e = m[4], f = m[5], g = m[6], h = m[7], i = m[8]
        let A = e * i - f * h, B = -(d * i - f * g), C = d * h - e * g
        let D = -(b * i - c * h), E = a * i - c * g, F = -(a * h - b * g)
        let G = b * f - c * e, H = -(a * f - c * d), I = a * e - b * d
        let det = a * A + b * B + c * C
        return Matrix3(values: [A, D, G, B, E, H, C, F, I].map { $0 / det })
    }
}
