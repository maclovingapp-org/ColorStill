import SwiftUI
import AppKit
import ColorStillCore

/// Scene values published by the focused main window for menu commands.
extension FocusedValues {
    @Entry var sidebarSelection: Binding<SidebarItem?>?
    /// Whether the focused window shows its inspector panel.
    @Entry var inspectorVisible: Binding<Bool>?
    /// The color the focused window is presenting (current color or the selected library item).
    @Entry var inspectedColors: [ColorValue]?
}

struct AppCommands: Commands {
    let model: AppModel

    @FocusedValue(\.sidebarSelection) private var sidebarSelection
    @FocusedValue(\.inspectorVisible) private var inspectorVisible
    @FocusedValue(\.inspectedColors) private var inspectedColors
    @Environment(\.openWindow) private var openWindow
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex
    @AppStorage(PreferenceKey.copyAfterPicking) private var copyAfterPicking = true
    @AppStorage(PreferenceKey.soundAfterPicking) private var soundAfterPicking = true

    /// Commands act on the focused window's selection, falling back to the current color.
    /// Only call this inside actions: it reads the live color.
    private var targets: [ColorValue] {
        if let inspectedColors, !inspectedColors.isEmpty { return inspectedColors }
        return [model.color]
    }

    /// The same targets for menu titles, using the settled color so menus aren't rebuilt on every edit tick.
    private var titleTargets: [ColorValue] {
        if let inspectedColors, !inspectedColors.isEmpty { return inspectedColors }
        return model.settledColor.map { [$0] } ?? []
    }

    private var isWorkspace: Bool {
        sidebarSelection == nil || sidebarSelection?.wrappedValue == .current
    }

    /// ⌘C and ⌘V act on colors unless a text field is being edited or another window is key.
    private var routesToColors: Bool {
        guard let window = NSApp.keyWindow, model.windows.contains(window) else { return false }
        return !(window.firstResponder is NSText)
    }

    private func sendToResponder(_ action: Selector) {
        NSApp.sendAction(action, to: nil, from: nil)
    }

    private func copyColors(format: ColorFormat? = nil) {
        if isWorkspace {
            model.copy(format: format, origin: .primary)
        } else if let inspectedColors, !inspectedColors.isEmpty {
            model.copy(inspectedColors, format: format)
        } else {
            NSSound.beep()
        }
    }

    private var isFavorite: Bool {
        let colors = titleTargets
        return !colors.isEmpty && colors.allSatisfy { model.library.isFavorite($0) }
    }

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Divider()
            Button("Pick Color") {
                Task { await model.pickColor(openWindow: { openWindow(id: SceneID.main) }) }
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(model.isSampling)
            Toggle("Copy \(defaultFormat.title) After Picking", isOn: $copyAfterPicking)
            Toggle("Play Sound After Picking", isOn: $soundAfterPicking)
        }

        CommandGroup(after: .newItem) {
            Button("New Palette") {
                model.createPalette()
            }
            .keyboardShortcut("n", modifiers: [.command, .shift])
        }

        CommandGroup(replacing: .pasteboard) {
            Button("Cut") { sendToResponder(#selector(NSText.cut(_:))) }
                .keyboardShortcut("x", modifiers: .command)
            Button("Copy") {
                if routesToColors { copyColors() } else { sendToResponder(#selector(NSText.copy(_:))) }
            }
            .keyboardShortcut("c", modifiers: .command)
            Button("Paste") {
                if routesToColors { model.pasteFromClipboard() } else { sendToResponder(#selector(NSText.paste(_:))) }
            }
            .keyboardShortcut("v", modifiers: .command)
            Button("Delete") { sendToResponder(#selector(NSText.delete(_:))) }
            Button("Select All") { sendToResponder(#selector(NSText.selectAll(_:))) }
                .keyboardShortcut("a", modifiers: .command)

            Divider()

            Button("Copy \(defaultFormat.title)") {
                copyColors(format: defaultFormat)
            }
            .keyboardShortcut("c", modifiers: [.command, .shift])

            Menu("Copy As") {
                ForEach(Array(ColorFormat.allCases.enumerated()), id: \.element) { index, format in
                    Button(format.menuTitle) {
                        copyColors(format: format)
                    }
                    .keyboardShortcut(KeyEquivalent(Character(String((index + 1) % 10))), modifiers: [.command, .option])
                }
            }

            Button("Copy Swatch") {
                model.copySwatch(targets.first)
            }
        }

        CommandMenu("Color") {
            Button("Pick Color") {
                Task { await model.pickColor(openWindow: { openWindow(id: SceneID.main) }) }
            }
            .keyboardShortcut("p", modifiers: [.command, .shift])
            .disabled(model.isSampling)
            Toggle("Copy \(defaultFormat.title) After Picking", isOn: $copyAfterPicking)
            Toggle("Play Sound After Picking", isOn: $soundAfterPicking)

            Divider()

            Button(isFavorite ? "Remove from Favorites" : "Add to Favorites") {
                let colors = targets
                if colors.count == 1 {
                    model.toggleFavorite(colors[0])
                } else if colors.allSatisfy({ model.library.isFavorite($0) }) {
                    for color in colors { model.library.toggleFavorite(color) }
                } else {
                    model.library.addFavorites(colors)
                }
            }
            .keyboardShortcut("d", modifiers: .command)

            Menu("Add to Palette") {
                ForEach(model.library.palettes) { palette in
                    Button(palette.name) { model.add(targets, toPalette: palette.id) }
                }
                if !model.library.palettes.isEmpty { Divider() }
                Button("New Palette with \(titleTargets.count > 1 ? "Colors" : "Color")") {
                    model.createPalette(with: targets)
                }
            }

            Divider()

            Button("Show Colors Panel") {
                model.showColorPanelForCurrentColor()
            }
            .keyboardShortcut("c", modifiers: [.command, .option])

            Divider()

            Button("Clear History…") {
                Task { await model.confirmClearHistory() }
            }
            .disabled(model.library.history.isEmpty)
        }

        CommandGroup(before: .sidebar) {
            Button("Current Color") { model.navigate(to: .current) }
                .keyboardShortcut("1", modifiers: .command)
            Button("Recents") { model.navigate(to: .recents) }
                .keyboardShortcut("2", modifiers: .command)
            Button("Favorites") { model.navigate(to: .favorites) }
                .keyboardShortcut("3", modifiers: .command)
            Divider()
        }

        CommandGroup(after: .sidebar) {
            Button(inspectorVisible?.wrappedValue == true ? "Hide Inspector" : "Show Inspector") {
                inspectorVisible?.wrappedValue.toggle()
            }
            .keyboardShortcut("i", modifiers: [.command, .control])
            .disabled(inspectorVisible == nil)
        }

        // There is no help book; remove the default item rather than leave a dead command.
        CommandGroup(replacing: .help) {}
    }
}
