import SwiftUI
import ColorStillCore

/// A lightweight list row: swatch, name, value and an optional trailing detail.
struct ColorRow: View {
    let color: ColorValue
    var detail: String?
    var detailImage: String?
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex

    var body: some View {
        HStack(spacing: 12) {
            Swatch(color: color, size: 28)
            VStack(alignment: .leading, spacing: 1) {
                Text(color.name)
                    .lineLimit(1)
                Text(color.string(defaultFormat))
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 8)
            if let detail {
                HStack(spacing: 5) {
                    if let detailImage {
                        Image(systemName: detailImage)
                            .accessibilityHidden(true)
                    }
                    Text(detail)
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(color.accessibilityDescription)
        .accessibilityValue(detail ?? "")
    }
}

/// Context-menu items shared by every color collection.
struct ColorContextMenu: View {
    @Environment(AppModel.self) private var model
    let colors: [ColorValue]
    var remove: (() -> Void)?
    var removeTitle = "Remove"

    var body: some View {
        if colors.count == 1 {
            Button("Use as Current Color") { model.restore(colors[0]) }
        }
        Button(colors.count == 1 ? "Copy \(Preferences.defaultFormat.title)" : "Copy \(colors.count) Colors") {
            model.copy(colors)
        }
        Menu("Copy As") {
            ForEach(ColorFormat.allCases) { format in
                Button(format.menuTitle) { model.copy(colors, format: format) }
            }
        }
        if colors.count == 1 {
            Button("Copy Swatch") { model.copySwatch(colors[0]) }
        }
        Divider()
        let allFavorite = colors.allSatisfy { model.library.isFavorite($0) }
        Button(allFavorite ? "Remove from Favorites" : "Add to Favorites") {
            if allFavorite {
                for color in colors { model.library.toggleFavorite(color) }
            } else {
                model.library.addFavorites(colors)
            }
        }
        Menu("Add to Palette") {
            PaletteMenuItems(colors: colors)
        }
        if let remove {
            Divider()
            Button(removeTitle, role: .destructive, action: remove)
        }
    }
}

// MARK: - Recents

struct HistoryListView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: Set<HistoryEntry.ID>
    @AppStorage(PreferenceKey.historyLimit) private var historyLimit = HistoryPolicy.defaultLimit

    private var entries: [HistoryEntry] { model.library.history }

    var body: some View {
        Group {
            if entries.isEmpty {
                ContentUnavailableView {
                    Label("No Recent Colors", systemImage: "clock")
                } description: {
                    Text("Colors you pick, paste or edit appear here automatically.")
                } actions: {
                    PickColorButton()
                }
            } else {
                List(selection: $selection) {
                    ForEach(entries) { entry in
                        ColorRow(color: entry.color, detail: entry.date.formatted(.relative(presentation: .named)), detailImage: entry.source.systemImage)
                            .help(entry.source.title)
                            .draggable(ColorTransfer(color: entry.color)) { Swatch(color: entry.color, size: 40) }
                            .tag(entry.id)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .contextMenu(forSelectionType: HistoryEntry.ID.self) { ids in
                    let colors = entries.filter { ids.contains($0.id) }.map(\.color)
                    if !colors.isEmpty {
                        ColorContextMenu(colors: colors, remove: { remove(ids) }, removeTitle: "Remove from Recents")
                    }
                } primaryAction: { ids in
                    if let entry = entries.first(where: { ids.contains($0.id) }) {
                        model.restore(entry.color, spaceName: entry.sourceSpaceName)
                    }
                }
                .onDeleteCommand { remove(selection) }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    CollectionFooter(text: "\(entries.count) of up to \(historyLimit) colors · Double-click to use") {
                        Button("Clear History…") { Task { await model.confirmClearHistory() } }
                            .help("Remove every recent color")
                    }
                }
            }
        }
        .onChange(of: entries.map(\.id)) { _, ids in selection.formIntersection(ids) }
    }

    private func remove(_ ids: Set<HistoryEntry.ID>) {
        model.library.removeHistory(ids)
        selection.subtract(ids)
    }
}

// MARK: - Favorites

struct FavoritesListView: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: Set<SavedColor.ID>

    private var favorites: [SavedColor] { model.library.favorites }

    var body: some View {
        Group {
            if favorites.isEmpty {
                ContentUnavailableView {
                    Label("No Favorites", systemImage: "star")
                } description: {
                    Text("Press ⌘D to favorite the current color, or drag a swatch onto Favorites in the sidebar.")
                }
            } else {
                List(selection: $selection) {
                    ForEach(favorites) { item in
                        ColorRow(color: item.color, detail: item.addedAt.formatted(date: .abbreviated, time: .omitted))
                            .draggable(ColorTransfer(color: item.color, savedID: item.id)) { Swatch(color: item.color, size: 40) }
                            .tag(item.id)
                    }
                    .dropDestination(for: ColorTransfer.self) { items, index in
                        model.library.placeFavorites(items.map { ($0.color, $0.savedID) }, at: index)
                    }
                }
                .listStyle(.inset)
                .scrollContentBackground(.hidden)
                .contextMenu(forSelectionType: SavedColor.ID.self) { ids in
                    let colors = favorites.filter { ids.contains($0.id) }.map(\.color)
                    if !colors.isEmpty {
                        ColorContextMenu(colors: colors, remove: { remove(ids) }, removeTitle: "Remove from Favorites")
                    }
                } primaryAction: { ids in
                    if let item = favorites.first(where: { ids.contains($0.id) }) { model.restore(item.color) }
                }
                .onDeleteCommand { remove(selection) }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    CollectionFooter(text: "Drag to reorder · Double-click to use") { EmptyView() }
                }
            }
        }
        .dropDestination(for: ColorTransfer.self) { items, _ in
            model.library.addFavorites(items.map(\.color))
            return !items.isEmpty
        }
        .onChange(of: favorites.map(\.id)) { _, ids in selection.formIntersection(ids) }
    }

    private func remove(_ ids: Set<SavedColor.ID>) {
        model.library.removeFavorites(ids)
        selection.subtract(ids)
    }
}

// MARK: - Palette

struct PaletteDetailView: View {
    @Environment(AppModel.self) private var model
    let paletteID: Palette.ID
    @Binding var selection: Set<SavedColor.ID>
    /// Asks the window to show the rename dialog.
    let rename: () -> Void
    /// Called after the palette is deleted.
    let didDelete: () -> Void

    private var palette: Palette? { model.library.palette(paletteID) }

    private var paletteActions: some View {
        Menu {
            Button("Rename…", action: rename)
            Divider()
            Button("Delete Palette…", role: .destructive) {
                Task { if await model.confirmDeletePalette(paletteID) { didDelete() } }
            }
        } label: {
            Image(systemName: "ellipsis.circle")
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Rename or delete this palette")
        .accessibilityLabel("Palette actions")
    }

    var body: some View {
        if let palette {
            VStack(spacing: 0) {
                if palette.colors.isEmpty {
                    ContentUnavailableView {
                        Label("This Palette Is Empty", systemImage: "swatchpalette")
                    } description: {
                        Text("Drag colors here from Recents or Favorites, or add the current color.")
                    } actions: {
                        HStack {
                            Button("Add Current Color") { model.add([model.color], toPalette: paletteID) }
                                .disabled(!model.hasColor)
                            Button("Rename…", action: rename)
                        }
                    }
                    .frame(maxHeight: .infinity)
                } else {
                    List(selection: $selection) {
                        Section {
                            ForEach(palette.colors) { item in
                                ColorRow(color: item.color)
                                    .draggable(ColorTransfer(color: item.color, savedID: item.id)) { Swatch(color: item.color, size: 40) }
                                    .tag(item.id)
                            }
                            .dropDestination(for: ColorTransfer.self) { items, index in
                                model.library.placeColors(items.map { ($0.color, $0.savedID) }, inPalette: paletteID, at: index)
                            }
                        } header: {
                            PaletteStrip(colors: palette.colors.map(\.color))
                                .padding(.vertical, 8)
                        }
                    }
                    .listStyle(.inset)
                .scrollContentBackground(.hidden)
                    .contextMenu(forSelectionType: SavedColor.ID.self) { ids in
                        let colors = palette.colors.filter { ids.contains($0.id) }.map(\.color)
                        if !colors.isEmpty {
                            ColorContextMenu(colors: colors, remove: { remove(ids) }, removeTitle: "Remove from Palette")
                        }
                    } primaryAction: { ids in
                        if let item = palette.colors.first(where: { ids.contains($0.id) }) { model.restore(item.color) }
                    }
                    .onDeleteCommand { remove(selection) }
                    .safeAreaInset(edge: .bottom, spacing: 0) {
                        CollectionFooter(text: "Drag to reorder") {
                            Button("Add Current Color") { model.add([model.color], toPalette: paletteID) }
                                .help("Add the current color to this palette")
                                .disabled(!model.hasColor)
                            Button("Copy All") { model.copy(palette.colors.map(\.color)) }
                                .help("Copy every color in this palette, one per line")
                            paletteActions
                        }
                    }
                }
            }
            .dropDestination(for: ColorTransfer.self) { items, _ in
                model.add(items.map(\.color), toPalette: paletteID)
                return !items.isEmpty
            }
            .onChange(of: palette.colors.map(\.id)) { _, ids in selection.formIntersection(ids) }
        } else {
            ContentUnavailableView("Palette Not Found", systemImage: "swatchpalette", description: Text("It may have been deleted."))
        }
    }

    private func remove(_ ids: Set<SavedColor.ID>) {
        model.library.removeColors(ids, fromPalette: paletteID)
        selection.subtract(ids)
    }
}

/// The palette seen as one continuous specimen.
private struct PaletteStrip: View {
    let colors: [ColorValue]
    private let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)

    var body: some View {
        HStack(spacing: 0) {
            ForEach(Array(colors.enumerated()), id: \.offset) { _, color in
                ZStack {
                    if color.hasTransparency { Checkerboard(square: 6) }
                    color.swiftUIColor
                }
                .help(color.name)
            }
        }
        .frame(height: 76)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Palette of \(colors.count) colors")
    }
}

struct CollectionFooter<Actions: View>: View {
    let text: String
    @ViewBuilder var actions: Actions

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Text(text)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutPriority(-1)
                Spacer(minLength: 8)
                actions
                    .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 7)
        }
        .background(.bar)
    }
}

struct PickColorButton: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow

    var body: some View {
        Button {
            Task { await model.pickColor(openWindow: { openWindow(id: SceneID.main) }) }
        } label: {
            Label("Pick Color", systemImage: "eyedropper")
        }
        .help("Pick a color from the screen (⇧⌘P)")
    }
}
