import SwiftUI
import AppKit
import ColorStillCore

enum SidebarItem: Hashable {
    case current
    case recents
    case favorites
    case palette(UUID)

    init?(rawValue: String) {
        switch rawValue {
        case "current": self = .current
        case "recents": self = .recents
        case "favorites": self = .favorites
        default:
            guard rawValue.hasPrefix("palette:"), let id = UUID(uuidString: String(rawValue.dropFirst(8))) else { return nil }
            self = .palette(id)
        }
    }

    var rawValue: String {
        switch self {
        case .current: "current"
        case .recents: "recents"
        case .favorites: "favorites"
        case .palette(let id): "palette:\(id.uuidString)"
        }
    }
}

/// What the inspector is showing.
enum InspectorTarget {
    case color(InspectedColor)
    case multiple(Int)
    case none
    /// First launch: nothing has been picked, pasted or edited yet.
    case awaitingColor
}

struct InspectedColor {
    var color: ColorValue
    var isCurrent: Bool
    var source: ColorSource?
    var spaceName: String?
    var date: Date?
}

struct MainWindowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @SceneStorage("sidebarSelection") private var storedSelection = SidebarItem.current.rawValue
    @SceneStorage("showInspector") private var showInspector = false

    /// Fixed layout: a 520pt-wide window, plus the inspector panel when it is open.
    static let contentWidth: CGFloat = 520
    static let compactWidth: CGFloat = 520
    static let inspectorWidth: CGFloat = 300
    /// Content height below the compact toolbar; the whole window is 640pt tall.
    static let windowHeight: CGFloat = 602
    @State private var historySelection = Set<HistoryEntry.ID>()
    @State private var favoriteSelection = Set<SavedColor.ID>()
    @State private var paletteSelection = Set<SavedColor.ID>()
    @State private var renamingPalette: Palette.ID?
    @State private var renameDraft = ""

    private var isRenaming: Binding<Bool> {
        Binding(get: { renamingPalette != nil }, set: { if !$0 { renamingPalette = nil } })
    }
    @State private var hostWindow: NSWindow?

    private var selection: Binding<SidebarItem?> {
        Binding(
            get: { SidebarItem(rawValue: storedSelection) ?? .current },
            set: { storedSelection = ($0 ?? .current).rawValue }
        )
    }

    private var currentItem: SidebarItem {
        let item = SidebarItem(rawValue: storedSelection) ?? .current
        if case .palette(let id) = item, model.library.palette(id) == nil { return .current }
        return item
    }

    var body: some View {
        // The window has a fixed size. Showing the inspector widens it by the panel's width,
        // and hiding it returns the window to its compact size. Navigation lives in the toolbar.
        HStack(spacing: 0) {
            detail
                .frame(width: Self.contentWidth)
                .frame(maxHeight: .infinity)
            if showInspector {
                Divider().ignoresSafeArea()
                InspectorPanel(item: currentItem, historySelection: historySelection,
                               favoriteSelection: favoriteSelection, paletteSelection: paletteSelection)
                    .frame(width: Self.inspectorWidth)
                    .frame(maxHeight: .infinity)
            }
        }
        .toolbar { toolbarContent }
        .toolbar(removing: .title)
        // No separate title bar: the window's glass runs under the toolbar, and the toolbar
        // controls float on it as their own glass.
        .toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        .navigationTitle(title)
        .frame(height: Self.windowHeight)
        // The whole body is Liquid Glass, faintly tinted by the selected color. It follows the settled
        // color: re-tinting full-window glass on every slider tick makes the window server recomposite it.
        .background {
            WindowGlassBackground(tint: model.settledColor)
                .ignoresSafeArea()
        }
        .containerBackground(.clear, for: .window)
        .background(WindowReader { window in
            model.windows.register(window)
            hostWindow = window
        })
        .overlay(alignment: .bottom) {
            if let notice = model.notice {
                NoticeBanner(notice: notice)
                    .padding(.bottom, 18)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                    .id(notice.id)
            }
        }
        .overlay(alignment: .top) {
            if let issue = model.library.persistenceIssue {
                PersistenceIssueBanner(message: issue) { model.library.persistenceIssue = nil }
                    .padding(.top, 8)
            }
        }
        .motion(.easeOut(duration: 0.2), value: model.notice, reduceMotion: reduceMotion)
        .onChange(of: model.showCurrentRequest) { selection.wrappedValue = .current }
        .onChange(of: model.navigationRequest) { _, request in
            // Only the window the user is working in follows menu navigation.
            guard let request, hostWindow == nil || hostWindow === model.windows.frontmost else { return }
            selection.wrappedValue = request.item
        }
        .onChange(of: model.paletteAwaitingName) { _, id in
            guard let id else { return }
            selection.wrappedValue = .palette(id)
            renamingPalette = id
            model.paletteAwaitingName = nil
        }
        .alert("Rename Palette", isPresented: isRenaming) {
            TextField("Palette Name", text: $renameDraft)
            Button("Rename") {
                if let id = renamingPalette { model.library.renamePalette(id, to: renameDraft) }
                renamingPalette = nil
            }
            .keyboardShortcut(.defaultAction)
            Button("Cancel", role: .cancel) { renamingPalette = nil }
        }
        .onChange(of: renamingPalette) { _, id in
            if let id { renameDraft = model.library.palette(id)?.name ?? "" }
        }
        .focusedSceneValue(\.sidebarSelection, selection)
        .focusedSceneValue(\.inspectorVisible, $showInspector)
        .onChange(of: showInspector) { _, shown in fitWindow(inspectorShown: shown) }
        .onChange(of: hostWindow) { fitWindow(inspectorShown: showInspector) }
        .focusedSceneValue(\.inspectedColors, inspectedColors)
    }

    private func toggleInspector() {
        showInspector.toggle()
    }

    /// Grows the window to the right for the inspector (or left, if it would leave the screen)
    /// and shrinks it back when the inspector closes. The window can't be resized by hand.
    private func fitWindow(inspectorShown shown: Bool) {
        guard let window = hostWindow else { return }
        DispatchQueue.main.async {
            let width = Self.compactWidth + (shown ? Self.inspectorWidth + 1 : 0)
            var frame = window.frame
            let contentHeight = window.contentRect(forFrameRect: frame).height
            frame.size.width = window.frameRect(forContentRect: NSRect(x: 0, y: 0, width: width, height: contentHeight)).width
            if let visible = window.screen?.visibleFrame, frame.maxX > visible.maxX {
                frame.origin.x = max(visible.minX, visible.maxX - frame.width)
            }
            guard frame != window.frame else { return }
            window.setFrame(frame, display: true, animate: !reduceMotion)
        }
    }

    // MARK: Detail

    @ViewBuilder
    private var detail: some View {
        switch currentItem {
        case .current:
            ColorWorkspaceView()
        case .recents:
            HistoryListView(selection: $historySelection)
        case .favorites:
            FavoritesListView(selection: $favoriteSelection)
        case .palette(let id):
            PaletteDetailView(paletteID: id, selection: $paletteSelection, rename: { renamingPalette = id }) {
                selection.wrappedValue = .current
            }
            .id(id)
        }
    }

    private var sectionBinding: Binding<SidebarItem> {
        Binding(get: { currentItem }, set: { selection.wrappedValue = $0 })
    }

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        // Two floating glass capsules over the window's glass: navigation left, actions right.
        ToolbarItem(placement: .navigation) {
            FloatingGlassGroup {
                Picker("Section", selection: sectionBinding) {
                    Label {
                        Text("Current Color")
                    } icon: {
                        Image(nsImage: SwatchImage.make(model.settledColor ?? .neutral, size: 14))
                            .renderingMode(.original)
                    }
                    .tag(SidebarItem.current)
                    Label("Recents", systemImage: "clock").tag(SidebarItem.recents)
                    Label("Favorites", systemImage: "star").tag(SidebarItem.favorites)
                }
                .pickerStyle(.segmented)
                .labelStyle(.iconOnly)
                .help("Current Color (⌘1) · Recents (⌘2) · Favorites (⌘3)")

                Divider().frame(height: 16)

                PalettesMenu(selection: sectionBinding)
                    .menuStyle(.borderlessButton)
                    .fixedSize()
            }
        }
        .floatingGlassHost()

        if #available(macOS 26.0, *) {
            ToolbarSpacer(.flexible)
        }

        ToolbarItem(placement: .primaryAction) {
            FloatingGlassGroup {
                Button {
                    Task { await model.pickColor(openWindow: { openWindow(id: SceneID.main) }) }
                } label: {
                    Label("Pick Color", systemImage: "eyedropper")
                        .labelStyle(.titleAndIcon)
                }
                .buttonStyle(.borderless)
                .help("Pick a color from anywhere on screen (⇧⌘P)")
                .accessibilityLabel("Pick Color")
                .disabled(model.isSampling)

                Divider().frame(height: 16)

                Button {
                    toggleInspector()
                } label: {
                    Label(showInspector ? "Hide Inspector" : "Show Inspector", systemImage: "sidebar.trailing")
                        .labelStyle(.iconOnly)
                }
                .buttonStyle(.borderless)
                .help(showInspector ? "Hide Inspector (⌃⌘I)" : "Show Inspector (⌃⌘I)")
                .accessibilityLabel(showInspector ? "Hide Inspector" : "Show Inspector")
            }
        }
        .floatingGlassHost()
    }

    // MARK: Titles

    private var title: String {
        switch currentItem {
        case .current: "Current Color"
        case .recents: "Recents"
        case .favorites: "Favorites"
        case .palette(let id): model.library.palette(id)?.name ?? "Palette"
        }
    }

    // MARK: Inspector target

    /// Library colors selected in the focused window, for menu commands. Nil in the workspace, where
    /// commands act on the current color (read when the command runs, not on every edit).
    private var inspectedColors: [ColorValue]? {
        switch currentItem {
        case .current:
            return nil
        case .recents:
            return model.library.history.filter { historySelection.contains($0.id) }.map(\.color)
        case .favorites:
            return model.library.favorites.filter { favoriteSelection.contains($0.id) }.map(\.color)
        case .palette(let id):
            return (model.library.palette(id)?.colors ?? []).filter { paletteSelection.contains($0.id) }.map(\.color)
        }
    }
}

/// Works out what the inspector shows. A separate view so that, in the workspace, only the inspector
/// re-renders while a slider is dragged.
private struct InspectorPanel: View {
    @Environment(AppModel.self) private var model
    let item: SidebarItem
    let historySelection: Set<HistoryEntry.ID>
    let favoriteSelection: Set<SavedColor.ID>
    let paletteSelection: Set<SavedColor.ID>

    var body: some View {
        InspectorView(target: target)
    }

    private var target: InspectorTarget {
        switch item {
        case .current:
            guard model.hasColor else { return .awaitingColor }
            return .color(InspectedColor(color: model.color, isCurrent: true, source: model.currentSource, spaceName: model.currentSpaceName, date: nil))
        case .recents:
            let items = model.library.history.filter { historySelection.contains($0.id) }
            if items.count > 1 { return .multiple(items.count) }
            guard let entry = items.first else { return .none }
            return .color(InspectedColor(color: entry.color, isCurrent: false, source: entry.source, spaceName: entry.sourceSpaceName, date: entry.date))
        case .favorites:
            return saved(model.library.favorites.filter { favoriteSelection.contains($0.id) })
        case .palette(let id):
            return saved((model.library.palette(id)?.colors ?? []).filter { paletteSelection.contains($0.id) })
        }
    }

    private func saved(_ items: [SavedColor]) -> InspectorTarget {
        if items.count > 1 { return .multiple(items.count) }
        guard let item = items.first else { return .none }
        return .color(InspectedColor(color: item.color, isCurrent: false, source: nil, spaceName: nil, date: item.addedAt))
    }
}

/// Shown when the library file can't be read or written.
private struct PersistenceIssueBanner: View {
    let message: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
                .accessibilityHidden(true)
            Text(message)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
            Button("Dismiss", action: dismiss)
                .controlSize(.small)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .frame(maxWidth: 560)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Warning: \(message)")
    }
}

/// Palettes in the toolbar: each shown with its own colors, plus New Palette.
private struct PalettesMenu: View {
    @Environment(AppModel.self) private var model
    @Binding var selection: SidebarItem

    private var selectedPalette: Palette? {
        if case .palette(let id) = selection { return model.library.palette(id) }
        return nil
    }

    var body: some View {
        Menu {
            if model.library.palettes.isEmpty {
                Text("No Palettes Yet")
            }
            ForEach(model.library.palettes) { palette in
                Button {
                    selection = .palette(palette.id)
                } label: {
                    Label {
                        Text(selectedPalette?.id == palette.id ? "\(palette.name)  ✓" : palette.name)
                    } icon: {
                        Image(nsImage: PaletteGlyphImage.make(palette.colors.map(\.color)))
                    }
                }
            }
            Divider()
            Button("New Palette…") { model.createPalette() }
        } label: {
            if let palette = selectedPalette {
                Label {
                    Text(palette.name)
                } icon: {
                    Image(nsImage: PaletteGlyphImage.make(palette.colors.map(\.color)))
                }
            } else {
                Label("Palettes", systemImage: "swatchpalette")
            }
        }
        .help(selectedPalette.map { "Palette: \($0.name)" } ?? "Palettes")
        .accessibilityLabel("Palettes")
        .accessibilityValue(selectedPalette?.name ?? "None selected")
    }
}

extension ToolbarContent {
    /// Lets our own glass capsule show without the toolbar adding a second background (macOS 26+).
    @ToolbarContentBuilder
    func floatingGlassHost() -> some ToolbarContent {
        if #available(macOS 26.0, *) {
            self.sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}

/// A row of toolbar controls on its own interactive Liquid Glass capsule, floating over the
/// window's glass. Falls back to a material capsule before macOS 26.
struct FloatingGlassGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        let row = HStack(spacing: 8) { content }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .controlSize(.regular)
        if #available(macOS 26.0, *) {
            row.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            row
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
        }
    }
}
