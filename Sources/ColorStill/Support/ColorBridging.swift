import AppKit
import SwiftUI
import CoreTransferable
import UniformTypeIdentifiers
import ColorStillCore

extension ColorValue {
    /// Converts any AppKit color with RGB-convertible components. Pattern and catalog colors without RGB return nil.
    init?(nsColor: NSColor) {
        guard let c = nsColor.usingColorSpace(.extendedSRGB) else { return nil }
        self.init(red: Double(c.redComponent), green: Double(c.greenComponent), blue: Double(c.blueComponent), alpha: Double(c.alphaComponent))
    }

    /// Extended sRGB NSColor, so wide-gamut values render accurately on P3 displays.
    var nsColor: NSColor {
        var components: [CGFloat] = [red, green, blue, alpha]
        return NSColor(colorSpace: .extendedSRGB, components: &components, count: 4)
    }

    /// Extended-range SwiftUI color.
    var swiftUIColor: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    var name: String { ColorNamer.describe(self) }

    /// The HEX string using the user's HEX preferences.
    var hexString: String { Preferences.formatter.hex(self) }

    func string(_ format: ColorFormat) -> String { Preferences.formatter.string(for: self, format: format) }

    /// Text color for labels drawn on top of this color. Uses perceptual (OKLab) lightness, which
    /// matches what reads better on saturated mid-tones more closely than the WCAG 2 luminance ratio.
    var legibleTextColor: Color {
        let base = Contrast.composite(self, over: .white).opaque
        return base.oklab.l > 0.68 ? Color.black.opacity(0.84) : Color.white
    }

    /// VoiceOver description, e.g. "Vivid Orange, HEX #FF8800, 50 percent opacity".
    var accessibilityDescription: String {
        var text = "\(name), \(Preferences.defaultFormat.accessibilityName) \(string(Preferences.defaultFormat))"
        if hasTransparency { text += ", \(Int((alpha * 100).rounded())) percent opacity" }
        if !isWithinSRGB { text += ", outside the s R G B gamut" }
        return text
    }
}

// MARK: - Drag and drop

extension UTType {
    /// Private in-app color type (declared in Info.plist).
    static let colorStillColor = UTType(exportedAs: "com.macloving.colorstill.color")
}

/// A color being dragged between parts of the app, or out to other apps as text.
struct ColorTransfer: Codable, Transferable, Sendable {
    var color: ColorValue
    /// Set when dragged from a favorites or palette list, so dropping it back in the same list reorders it.
    var savedID: UUID?

    init(color: ColorValue, savedID: UUID? = nil) {
        self.color = color
        self.savedID = savedID
    }

    static var transferRepresentation: some TransferRepresentation {
        CodableRepresentation(contentType: .colorStillColor)
        ProxyRepresentation(exporting: { (item: ColorTransfer) in item.color.string(Preferences.defaultFormat) },
                            importing: { (text: String) in ColorTransfer(color: try ColorParser.parse(text)) })
    }
}
