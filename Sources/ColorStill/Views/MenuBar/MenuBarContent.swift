import SwiftUI
import ColorStillCore

/// The concise menu bar menu: pick, copy, recent colors, open window, settings, quit.
struct MenuBarContent: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex
    @AppStorage(PreferenceKey.copyAfterPicking) private var copyAfterPicking = true
    @AppStorage(PreferenceKey.soundAfterPicking) private var soundAfterPicking = true

    var body: some View {
        Button("Pick Color") {
            Task { await model.pickColor(openWindow: { openWindow(id: SceneID.main) }) }
        }
        .keyboardShortcut("p", modifiers: [.command, .shift])
        .disabled(model.isSampling)

        Toggle("Copy \(defaultFormat.title) After Picking", isOn: $copyAfterPicking)
        Toggle("Play Sound After Picking", isOn: $soundAfterPicking)

        // The status-item menu follows the settled color so it isn't rebuilt on every slider tick.
        if let settled = model.settledColor {
            Button {
                model.copy(format: defaultFormat)
            } label: {
                Label { Text("Copy \(defaultFormat.title)") } icon: { Image(nsImage: SwatchImage.make(settled)) }
            }
        }

        let recents = Array(model.library.history.prefix(6))
        if !recents.isEmpty {
            Divider()
            Section("Recent Colors — Click to Copy") {
                ForEach(recents) { entry in
                    Button {
                        model.apply(entry.color, source: .restored, spaceName: entry.sourceSpaceName)
                        model.copy(entry.color, format: defaultFormat)
                    } label: {
                        Label { Text(entry.color.string(.hex)) } icon: { Image(nsImage: SwatchImage.make(entry.color)) }
                    }
                }
            }
        }

        Divider()

        Button("Open ColorStill") {
            model.revealMainWindow(openWindow: { openWindow(id: SceneID.main) })
        }
        Button("Settings…") {
            NSApp.activate()
            openSettings()
        }
        .keyboardShortcut(",", modifiers: .command)

        Divider()

        Button("Quit ColorStill") {
            NSApp.terminate(nil)
        }
        .keyboardShortcut("q", modifiers: .command)
    }
}
