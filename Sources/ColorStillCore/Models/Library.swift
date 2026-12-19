import Foundation

/// Where a color in the library came from.
public enum ColorSource: String, Codable, Sendable, CaseIterable {
    case sampled
    case edited
    case pasted
    case colorPanel
    case restored

    public var title: String {
        switch self {
        case .sampled: "Sampled from screen"
        case .edited: "Edited"
        case .pasted: "Pasted"
        case .colorPanel: "System color panel"
        case .restored: "Restored"
        }
    }

    public var systemImage: String {
        switch self {
        case .sampled: "eyedropper"
        case .edited: "slider.horizontal.3"
        case .pasted: "doc.on.clipboard"
        case .colorPanel: "paintpalette"
        case .restored: "clock.arrow.circlepath"
        }
    }
}

public struct HistoryEntry: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var color: ColorValue
    public var date: Date
    public var source: ColorSource
    /// Localized name of the color space the sample was taken in (for example "Display P3").
    public var sourceSpaceName: String?

    public init(id: UUID = UUID(), color: ColorValue, date: Date, source: ColorSource, sourceSpaceName: String? = nil) {
        self.id = id
        self.color = color
        self.date = date
        self.source = source
        self.sourceSpaceName = sourceSpaceName
    }
}

public struct SavedColor: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var color: ColorValue
    public var addedAt: Date

    public init(id: UUID = UUID(), color: ColorValue, addedAt: Date) {
        self.id = id
        self.color = color
        self.addedAt = addedAt
    }
}

public struct Palette: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var name: String
    public var colors: [SavedColor]
    public var createdAt: Date

    public init(id: UUID = UUID(), name: String, colors: [SavedColor] = [], createdAt: Date) {
        self.id = id
        self.name = name
        self.colors = colors
        self.createdAt = createdAt
    }
}

/// The current color and where it came from, restored at launch.
public struct CurrentColorState: Codable, Hashable, Sendable {
    public var color: ColorValue
    public var source: ColorSource
    public var sourceSpaceName: String?

    public init(color: ColorValue, source: ColorSource, sourceSpaceName: String? = nil) {
        self.color = color
        self.source = source
        self.sourceSpaceName = sourceSpaceName
    }
}

/// Everything persisted to disk, as a single versioned document.
public struct LibrarySnapshot: Codable, Hashable, Sendable {
    public static let currentVersion = 1

    public var version: Int
    public var current: CurrentColorState?
    public var history: [HistoryEntry]
    public var favorites: [SavedColor]
    public var palettes: [Palette]

    public init(current: CurrentColorState? = nil, history: [HistoryEntry] = [], favorites: [SavedColor] = [], palettes: [Palette] = []) {
        self.version = Self.currentVersion
        self.current = current
        self.history = history
        self.favorites = favorites
        self.palettes = palettes
    }

    public static let empty = LibrarySnapshot()

    enum CodingKeys: String, CodingKey { case version, current, history, favorites, palettes }

    /// Lenient decoding: missing collections become empty rather than failing the whole document.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        current = try c.decodeIfPresent(CurrentColorState.self, forKey: .current)
        history = try c.decodeIfPresent([HistoryEntry].self, forKey: .history) ?? []
        favorites = try c.decodeIfPresent([SavedColor].self, forKey: .favorites) ?? []
        palettes = try c.decodeIfPresent([Palette].self, forKey: .palettes) ?? []
    }
}
