import SwiftUI
import AppKit
import ColorStillCore

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("General", systemImage: "gearshape") {
                GeneralSettings()
            }
            Tab("Copying", systemImage: "doc.on.doc") {
                CopySettings()
            }
            Tab("History", systemImage: "clock") {
                HistorySettings()
            }
        }
        .frame(width: 500)
        .scenePadding(.bottom)
    }
}

private struct GeneralSettings: View {
    /// The marketing version ("1.4.1"); the build number is never shown on screen.
    static var versionText: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
    }

    @AppStorage(PreferenceKey.showMenuBarExtra) private var showMenuBarExtra = true
    @AppStorage(PreferenceKey.openWindowAtLaunch) private var openWindowAtLaunch = true
    @AppStorage(PreferenceKey.copyAfterPicking) private var copyAfterPicking = true
    @AppStorage(PreferenceKey.soundAfterPicking) private var soundAfterPicking = true
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex
    @AppStorage(PreferenceKey.appearance) private var appearance: AppAppearance = .system

    var body: some View {
        Form {
            Section {
                Picker("Appearance", selection: $appearance) {
                    ForEach(AppAppearance.allCases) { Text($0.title).tag($0) }
                }
            }

            Section {
                Toggle("Show ColorStill in the menu bar", isOn: $showMenuBarExtra)
                Toggle("Open the main window at launch", isOn: $openWindowAtLaunch)
                    .disabled(!showMenuBarExtra)
            } footer: {
                Text(showMenuBarExtra
                     ? "When the window doesn't open at launch, use the menu bar item or the Dock icon."
                     : "Without the menu bar item, the main window always opens at launch.")
                    .settingsFootnote()
            }

            Section {
                Toggle("Copy \(defaultFormat.title) automatically after picking", isOn: $copyAfterPicking)
                Toggle("Play a sound after picking", isOn: $soundAfterPicking)
                    .onChange(of: soundAfterPicking) { _, on in if on { PickSound.play() } }
            } footer: {
                Text("When you pick a color from the screen, its \(defaultFormat.menuTitle) value can be copied right away and a short sound confirms the pick.")
                    .settingsFootnote()
            }

            Section {
                LabeledContent("Version") {
                    Text(Self.versionText)
                        .monospacedDigit()
                        .textSelection(.enabled)
                }
                LabeledContent("Preferences") {
                    Button("Reset to Defaults…") {
                        Task {
                            let confirmed = await ConfirmationAlert.confirm(
                                title: "Reset Preferences?",
                                message: "All settings return to their defaults. Your history, favorites and palettes are kept.",
                                confirmTitle: "Reset"
                            )
                            if confirmed { Preferences.resetAll() }
                        }
                    }
                }
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(height: 420)
    }
}

private struct CopySettings: View {
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex
    @AppStorage(PreferenceKey.uppercaseHex) private var uppercaseHex = true
    @AppStorage(PreferenceKey.hexIncludesHash) private var includeHash = true
    @AppStorage(PreferenceKey.alphaMode) private var alphaMode: AlphaMode = .automatic

    private static let sample = ColorValue(red8: 58, green8: 123, blue8: 213)
    private static let translucentSample = ColorValue(red8: 58, green8: 123, blue8: 213, alpha: 0.6)

    var body: some View {
        let formatter = ColorFormatter(options: FormatOptions(uppercaseHex: uppercaseHex, hexIncludesHash: includeHash, alphaMode: alphaMode))
        Form {
            Section {
                Picker("Default format", selection: $defaultFormat) {
                    ForEach(ColorFormat.allCases) { Text($0.menuTitle).tag($0) }
                }
            } footer: {
                Text("Used by ⌘C and ⇧⌘C, the Copy button, the menu bar item and drag and drop.")
                    .settingsFootnote()
            }

            Section("HEX") {
                Picker("Letters", selection: $uppercaseHex) {
                    Text("Uppercase").tag(true)
                    Text("Lowercase").tag(false)
                }
                .pickerStyle(.segmented)
                Toggle("Include # prefix", isOn: $includeHash)
            }

            Section {
                Picker("Include alpha", selection: $alphaMode) {
                    ForEach(AlphaMode.allCases) { Text($0.title).tag($0) }
                }
                LabeledContent("Opaque") {
                    Text(formatter.string(for: Self.sample, format: defaultFormat))
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
                LabeledContent("Translucent") {
                    Text(formatter.string(for: Self.translucentSample, format: defaultFormat))
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                }
            } header: {
                Text("Alpha")
            } footer: {
                Text("Applies to HEX, RGB, HSL, CSS and SwiftUI output. AppKit code always includes alpha because the initializer requires it.")
                    .settingsFootnote()
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(height: 440)
    }
}

private struct HistorySettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage(PreferenceKey.historyLimit) private var historyLimit = HistoryPolicy.defaultLimit

    var body: some View {
        Form {
            Section {
                Picker("Keep up to", selection: $historyLimit) {
                    ForEach(HistoryPolicy.limitChoices, id: \.self) { Text("\($0) colors").tag($0) }
                }
                LabeledContent("Saved now") {
                    Text("\(model.library.history.count) \(model.library.history.count == 1 ? "color" : "colors")")
                        .monospacedDigit()
                }
            } footer: {
                Text("Picked, pasted and edited colors are saved automatically. A color that's already in the list moves to the top instead of repeating, and quick adjustments are combined into one entry.")
                    .settingsFootnote()
            }

            Section {
                LabeledContent("History") {
                    Button("Clear History…", role: .destructive) {
                        Task { await model.confirmClearHistory() }
                    }
                    .disabled(model.library.history.isEmpty)
                }
                LabeledContent("Library file") {
                    Button("Show in Finder") {
                        let url = model.library.fileURL
                        if FileManager.default.fileExists(atPath: url.path) {
                            NSWorkspace.shared.activateFileViewerSelecting([url])
                        } else {
                            NSWorkspace.shared.open(url.deletingLastPathComponent().deletingLastPathComponent())
                        }
                    }
                }
            } footer: {
                Text("History, favorites and palettes are stored only on this Mac.")
                    .settingsFootnote()
            }
        }
        .formStyle(.grouped)
        .scrollDisabled(true)
        .frame(height: 300)
        .onChange(of: historyLimit) { model.library.applyHistoryLimit() }
    }
}

private extension Text {
    func settingsFootnote() -> some View {
        self.font(.footnote)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}
