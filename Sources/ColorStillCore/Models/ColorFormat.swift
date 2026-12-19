import Foundation

/// Every textual representation the app can display and copy.
public enum ColorFormat: String, CaseIterable, Codable, Identifiable, Sendable {
    case hex
    case rgb
    case hsl
    case hsb
    case cssRGB
    case cssHSL
    case cssOKLCH
    case cssDisplayP3
    case swiftUI
    case appKit

    public var id: String { rawValue }

    /// Label shown next to the value.
    public var title: String {
        switch self {
        case .hex: "HEX"
        case .rgb: "RGB"
        case .hsl: "HSL"
        case .hsb: "HSB"
        case .cssRGB: "CSS rgb()"
        case .cssHSL: "CSS hsl()"
        case .cssOKLCH: "CSS oklch()"
        case .cssDisplayP3: "CSS P3"
        case .swiftUI: "SwiftUI"
        case .appKit: "AppKit"
        }
    }

    /// Longer name for menus and settings.
    public var menuTitle: String {
        switch self {
        case .hex: "HEX"
        case .rgb: "RGB"
        case .hsl: "HSL"
        case .hsb: "HSB / HSV"
        case .cssRGB: "CSS rgb()"
        case .cssHSL: "CSS hsl()"
        case .cssOKLCH: "CSS oklch()"
        case .cssDisplayP3: "CSS color(display-p3)"
        case .swiftUI: "SwiftUI Color"
        case .appKit: "AppKit NSColor"
        }
    }

    /// Spoken description for VoiceOver.
    public var accessibilityName: String {
        switch self {
        case .hex: "Hex"
        case .rgb: "R G B"
        case .hsl: "H S L"
        case .hsb: "H S B"
        case .cssRGB: "CSS R G B function"
        case .cssHSL: "CSS H S L function"
        case .cssOKLCH: "CSS OK L C H function"
        case .cssDisplayP3: "CSS Display P3 color function"
        case .swiftUI: "SwiftUI Color initializer"
        case .appKit: "AppKit NS Color initializer"
        }
    }
}

/// When alpha is written into HEX and CSS output.
public enum AlphaMode: String, CaseIterable, Codable, Identifiable, Sendable {
    case automatic
    case always
    case never

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .automatic: "When Transparent"
        case .always: "Always"
        case .never: "Never"
        }
    }

    public func includesAlpha(for color: ColorValue) -> Bool {
        switch self {
        case .automatic: color.hasTransparency
        case .always: true
        case .never: false
        }
    }
}

/// User-configurable output options.
public struct FormatOptions: Hashable, Sendable {
    public var uppercaseHex: Bool
    public var hexIncludesHash: Bool
    public var alphaMode: AlphaMode

    public init(uppercaseHex: Bool = true, hexIncludesHash: Bool = true, alphaMode: AlphaMode = .automatic) {
        self.uppercaseHex = uppercaseHex
        self.hexIncludesHash = hexIncludesHash
        self.alphaMode = alphaMode
    }

    public static let standard = FormatOptions()
}
