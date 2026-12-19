import AppKit
import ColorStillCore

/// UserDefaults keys shared by `@AppStorage` properties and non-view code.
enum PreferenceKey {
    static let defaultFormat = "defaultCopyFormat"
    static let uppercaseHex = "uppercaseHex"
    static let hexIncludesHash = "hexIncludesHash"
    static let alphaMode = "alphaMode"
    static let historyLimit = "historyLimit"
    static let showMenuBarExtra = "showMenuBarExtra"
    static let openWindowAtLaunch = "openWindowAtLaunch"
    static let copyAfterPicking = "copyAfterPicking"
    static let soundAfterPicking = "soundAfterPicking"
    static let editorModel = "editorModel"
    static let contrastBackground = "contrastBackground"
    static let contrastSwapped = "contrastSwapped"
    static let appearance = "appearance"

    /// Keys reset by "Reset Preferences". The library itself is never touched.
    static let resettable = [
        defaultFormat, uppercaseHex, hexIncludesHash, alphaMode, historyLimit, showMenuBarExtra,
        openWindowAtLaunch, copyAfterPicking, soundAfterPicking, editorModel, contrastBackground, contrastSwapped, appearance,
    ]
}

/// Typed, thread-safe access to preferences for code that isn't a SwiftUI view.
enum Preferences {
    nonisolated static func registerDefaults() {
        UserDefaults.standard.register(defaults: [
            PreferenceKey.defaultFormat: ColorFormat.hex.rawValue,
            PreferenceKey.uppercaseHex: true,
            PreferenceKey.hexIncludesHash: true,
            PreferenceKey.alphaMode: AlphaMode.automatic.rawValue,
            PreferenceKey.historyLimit: HistoryPolicy.defaultLimit,
            PreferenceKey.showMenuBarExtra: true,
            PreferenceKey.openWindowAtLaunch: true,
            PreferenceKey.copyAfterPicking: true,
            PreferenceKey.soundAfterPicking: true,
            PreferenceKey.editorModel: EditorModel.rgb.rawValue,
            PreferenceKey.contrastSwapped: false,
            PreferenceKey.appearance: AppAppearance.system.rawValue,
        ])
    }

    nonisolated static var defaultFormat: ColorFormat {
        ColorFormat(rawValue: UserDefaults.standard.string(forKey: PreferenceKey.defaultFormat) ?? "") ?? .hex
    }

    nonisolated static var formatOptions: FormatOptions {
        let d = UserDefaults.standard
        return FormatOptions(
            uppercaseHex: d.bool(forKey: PreferenceKey.uppercaseHex),
            hexIncludesHash: d.bool(forKey: PreferenceKey.hexIncludesHash),
            alphaMode: AlphaMode(rawValue: d.string(forKey: PreferenceKey.alphaMode) ?? "") ?? .automatic
        )
    }

    nonisolated static var formatter: ColorFormatter { ColorFormatter(options: formatOptions) }

    nonisolated static var historyLimit: Int {
        let value = UserDefaults.standard.integer(forKey: PreferenceKey.historyLimit)
        return HistoryPolicy.limitChoices.contains(value) ? value : HistoryPolicy.defaultLimit
    }

    nonisolated static var soundAfterPicking: Bool { UserDefaults.standard.bool(forKey: PreferenceKey.soundAfterPicking) }

    nonisolated static var copyAfterPicking: Bool { UserDefaults.standard.bool(forKey: PreferenceKey.copyAfterPicking) }

    /// The main window always opens at launch when there is no menu bar item to reach the app from.
    nonisolated static var opensWindowAtLaunch: Bool {
        let d = UserDefaults.standard
        return d.bool(forKey: PreferenceKey.openWindowAtLaunch) || !d.bool(forKey: PreferenceKey.showMenuBarExtra)
    }

    static func resetAll() {
        for key in PreferenceKey.resettable { UserDefaults.standard.removeObject(forKey: key) }
    }
}

/// App-level appearance override.
enum AppAppearance: String, CaseIterable, Identifiable {
    case system, light, dark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Match System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var nsAppearance: NSAppearance? {
        switch self {
        case .system: nil
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        }
    }

    static var current: AppAppearance {
        AppAppearance(rawValue: UserDefaults.standard.string(forKey: PreferenceKey.appearance) ?? "") ?? .system
    }

    /// Applies the stored preference to the whole app.
    @MainActor
    static func applyCurrent() {
        let appearance = current.nsAppearance
        if NSApp.appearance != appearance { NSApp.appearance = appearance }
    }
}

/// The component model shown in the editor.
enum EditorModel: String, CaseIterable, Identifiable {
    case rgb, hsb, hsl
    var id: String { rawValue }
    var title: String { rawValue.uppercased() }
}
