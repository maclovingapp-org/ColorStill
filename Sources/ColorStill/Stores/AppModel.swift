import AppKit
import Observation
import ColorStillCore

/// A short, transient message shown at the bottom of the window.
struct Notice: Identifiable, Equatable {
    let id = UUID()
    var text: String
    var systemImage: String
    var isWarning = false
}

/// Identifies which control just copied, so it can show a brief "Copied" state.
struct CopyFeedback: Equatable {
    let id = UUID()
    var format: ColorFormat
    var origin: Origin

    enum Origin: Equatable { case primary, formatRow, other }
}

/// App-wide state: the current color, editing, sampling, clipboard and the persisted library.
@MainActor
@Observable
final class AppModel {
    #if BENCHMARK
    static let shared = AppModel(library: Benchmark.makeLibrary())
    #else
    static let shared = AppModel()
    #endif

    let library: LibraryStore

    private(set) var edit: ColorEditState
    private(set) var currentSource: ColorSource
    private(set) var currentSpaceName: String?
    /// False until the user picks, pastes, edits or restores a color for the first time.
    private(set) var hasColor: Bool
    private(set) var isSampling = false
    /// Bumped for discrete color changes (pick, paste, restore, drop). Views animate on this rather than
    /// on the color itself, so continuous edits (sliders, typing, the Colors panel) redraw once per change
    /// instead of starting a new animation on every tick.
    private(set) var colorTransition = 0
    /// Incremented whenever the main window should switch to the Current section.
    private(set) var showCurrentRequest = 0
    private(set) var copyFeedback: CopyFeedback?
    /// A newly created palette whose name the focused window should start editing.
    var paletteAwaitingName: Palette.ID?
    /// A section the key main window should show (set by menu commands).
    private(set) var navigationRequest: NavigationRequest?

    struct NavigationRequest: Equatable {
        let id = UUID()
        var item: SidebarItem
    }

    func navigate(to item: SidebarItem) {
        navigationRequest = NavigationRequest(item: item)
    }
    var notice: Notice?

    /// The second color used by the contrast checker.
    var contrastPartner: ColorValue {
        didSet {
            UserDefaults.standard.set(ColorFormatter.canonical.hex(contrastPartner, forceAlpha: true), forKey: PreferenceKey.contrastBackground)
            if !isReceivingPanelChange { colorPanel.push(contrastPartner, for: .contrastPartner) }
        }
    }
    /// When true, the inspected color is the background and `contrastPartner` is the text.
    var contrastSwapped: Bool {
        didSet { UserDefaults.standard.set(contrastSwapped, forKey: PreferenceKey.contrastSwapped) }
    }

    @ObservationIgnored let windows = MainWindowRegistry()
    @ObservationIgnored let colorPanel = SystemColorPanelBridge()
    @ObservationIgnored private let sampler = ColorSamplingService()
    @ObservationIgnored private var editCommitTask: Task<Void, Never>?
    /// An edit that hasn't reached the library yet, because it may still be changing.
    @ObservationIgnored private var hasUncommittedEdit = false
    @ObservationIgnored private var feedbackTask: Task<Void, Never>?
    @ObservationIgnored private var noticeTask: Task<Void, Never>?
    @ObservationIgnored private var isReceivingPanelChange = false

    var color: ColorValue { edit.color }

    /// The color as last committed (after a pick, or once an edit settles). Secondary UI that doesn't need
    /// to track a drag frame by frame — menus, the menu bar item, the toolbar icon, the window tint —
    /// reads this, so a slider drag only re-renders the workspace.
    var settledColor: ColorValue? {
        guard hasColor else { return nil }
        return library.current?.color ?? edit.color
    }

    init(library: LibraryStore? = nil) {
        Preferences.registerDefaults()
        let library = library ?? LibraryStore()
        self.library = library
        if let current = library.current {
            edit = ColorEditState(color: current.color)
            currentSource = current.source
            currentSpaceName = current.sourceSpaceName
            hasColor = true
        } else if let latest = library.history.first {
            edit = ColorEditState(color: latest.color)
            currentSource = latest.source
            currentSpaceName = latest.sourceSpaceName
            hasColor = true
        } else {
            edit = ColorEditState(color: .neutral)
            currentSource = .edited
            hasColor = false
        }
        let storedPartner = UserDefaults.standard.string(forKey: PreferenceKey.contrastBackground).flatMap { try? ColorParser.parse($0) }
        contrastPartner = storedPartner ?? .white
        contrastSwapped = UserDefaults.standard.bool(forKey: PreferenceKey.contrastSwapped)
    }

    // MARK: Setting the color

    /// Replaces the current color from a discrete source. By default it is recorded in history immediately;
    /// `record: false` is used when choosing a color that is already shown in the recent-colors strip.
    func apply(_ color: ColorValue, source: ColorSource, spaceName: String? = nil, record: Bool = true) {
        editCommitTask?.cancel()
        hasUncommittedEdit = false
        colorTransition &+= 1
        edit.setColor(color)
        currentSource = source
        currentSpaceName = (source == .sampled || source == .restored) ? spaceName : nil
        hasColor = true
        if record { library.record(color, source: source, sourceSpaceName: currentSpaceName) }
        persistCurrent()
        colorPanel.push(color, for: .currentColor)
    }

    /// Applies a continuous edit (sliders, fields, color panel). History is updated once the value settles.
    func updateEdit(source: ColorSource = .edited, _ mutate: (inout ColorEditState) -> Void) {
        let before = edit.color
        mutate(&edit)
        guard edit.color != before || !hasColor else { return }
        currentSource = source
        currentSpaceName = nil
        hasColor = true
        if source != .colorPanel { colorPanel.push(edit.color, for: .currentColor) }
        editCommitTask?.cancel()
        hasUncommittedEdit = true
        editCommitTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(900))
            guard !Task.isCancelled else { return }
            self?.commitEdit()
        }
    }

    /// Records an edit that is still waiting to settle. Also called when quitting, so the last change isn't lost.
    func commitEdit() {
        editCommitTask?.cancel()
        guard hasUncommittedEdit else { return }
        hasUncommittedEdit = false
        library.record(edit.color, source: .edited)
        persistCurrent()
    }

    /// Parses typed text (HEX field). Returns an error for inline display instead of throwing.
    func applyTyped(_ text: String) -> ColorParseError? {
        do {
            let value = try ColorParser.parse(text)
            updateEdit { $0.setColor(value) }
            return nil
        } catch {
            return error
        }
    }

    func restore(_ color: ColorValue, spaceName: String? = nil) {
        apply(color, source: .restored, spaceName: spaceName)
        showCurrentRequest += 1
    }

    private func persistCurrent() {
        library.setCurrent(CurrentColorState(color: edit.color, source: currentSource, sourceSpaceName: currentSpaceName))
    }

    // MARK: Sampling

    /// Samples a color from the screen. `openWindow` is used when no main window exists to show the result.
    func pickColor(openWindow: (() -> Void)? = nil) async {
        guard !isSampling else { return }
        isSampling = true
        defer { isSampling = false }
        guard let sample = await sampler.sample() else {
            post("Sampling cancelled", systemImage: "eyedropper")
            return
        }
        apply(sample.color, source: .sampled, spaceName: sample.spaceName)
        if Preferences.soundAfterPicking { PickSound.play() }
        if Preferences.copyAfterPicking {
            let format = Preferences.defaultFormat
            copy(format: format, origin: .primary)
            post("Copied \(sample.color.string(format))", systemImage: "checkmark")
        }
        showCurrentRequest += 1
        revealMainWindow(openWindow: openWindow)
        Announcer.announce("Picked \(sample.color.accessibilityDescription)")
    }

    func revealMainWindow(openWindow: (() -> Void)?) {
        NSApp.activate()
        if let window = windows.frontmost {
            if window.isMiniaturized { window.deminiaturize(nil) }
            window.makeKeyAndOrderFront(nil)
        } else {
            openWindow?()
        }
    }

    // MARK: Clipboard

    func text(for color: ColorValue? = nil, format: ColorFormat? = nil) -> String {
        (color ?? self.color).string(format ?? Preferences.defaultFormat)
    }

    func copy(_ color: ColorValue? = nil, format: ColorFormat? = nil, origin: CopyFeedback.Origin = .other) {
        let format = format ?? Preferences.defaultFormat
        PasteboardService.copy(text(for: color, format: format))
        showCopyFeedback(format: format, origin: origin)
    }

    /// Copies several colors, one per line.
    func copy(_ colors: [ColorValue], format: ColorFormat? = nil) {
        guard !colors.isEmpty else { return }
        let format = format ?? Preferences.defaultFormat
        PasteboardService.copy(colors.map { $0.string(format) }.joined(separator: "\n"))
        showCopyFeedback(format: format, origin: .other, count: colors.count)
    }

    func copySwatch(_ color: ColorValue? = nil) {
        let value = color ?? self.color
        PasteboardService.copySwatch(value, text: text(for: value))
        post("Copied swatch", systemImage: "swatchpalette")
        Announcer.announce("Copied swatch")
    }

    private func showCopyFeedback(format: ColorFormat, origin: CopyFeedback.Origin, count: Int = 1) {
        let feedback = CopyFeedback(format: format, origin: origin)
        copyFeedback = feedback
        if origin == .other {
            post(count > 1 ? "Copied \(count) colors as \(format.title)" : "Copied \(format.title)", systemImage: "checkmark")
        }
        Announcer.announce(count > 1 ? "Copied \(count) colors" : "Copied \(format.accessibilityName)")
        feedbackTask?.cancel()
        feedbackTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled, let self, self.copyFeedback == feedback else { return }
            self.copyFeedback = nil
        }
    }

    func pasteFromClipboard() {
        switch PasteboardService.readColor() {
        case .color(let value):
            apply(value, source: .pasted)
            showCurrentRequest += 1
            Announcer.announce("Pasted \(value.accessibilityDescription)")
        case .invalid(let error):
            post(error == .unrecognized ? "The clipboard doesn't contain a recognizable color" : error.message, systemImage: "exclamationmark.circle", isWarning: true)
        case .empty:
            post("The clipboard is empty", systemImage: "doc.on.clipboard", isWarning: true)
        }
    }

    // MARK: Notices

    func post(_ text: String, systemImage: String, isWarning: Bool = false) {
        let notice = Notice(text: text, systemImage: systemImage, isWarning: isWarning)
        self.notice = notice
        if isWarning { Announcer.announce(text) }
        noticeTask?.cancel()
        noticeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(isWarning ? 4 : 2.2))
            guard !Task.isCancelled, let self, self.notice == notice else { return }
            self.notice = nil
        }
    }

    // MARK: Favorites and palettes

    func toggleFavorite(_ color: ColorValue? = nil) {
        let value = color ?? self.color
        let isFavorite = library.toggleFavorite(value)
        Announcer.announce(isFavorite ? "Added to Favorites" : "Removed from Favorites")
    }

    func add(_ colors: [ColorValue], toPalette id: Palette.ID) {
        let added = library.add(colors, toPalette: id)
        let name = library.palette(id)?.name ?? "palette"
        if added == 0 {
            post("Already in “\(name)”", systemImage: "swatchpalette")
        } else {
            post(added == 1 ? "Added to “\(name)”" : "Added \(added) colors to “\(name)”", systemImage: "swatchpalette")
        }
    }

    @discardableResult
    func createPalette(with colors: [ColorValue] = []) -> Palette.ID {
        let id = library.createPalette(colors: colors)
        paletteAwaitingName = id
        return id
    }

    func confirmClearHistory() async {
        guard !library.history.isEmpty else { return }
        let count = library.history.count
        let confirmed = await ConfirmationAlert.confirm(
            title: "Clear History?",
            message: "This removes all \(count) recent \(count == 1 ? "color" : "colors"). Favorites and palettes are kept.",
            confirmTitle: "Clear History"
        )
        if confirmed { library.clearHistory() }
    }

    func confirmDeletePalette(_ id: Palette.ID) async -> Bool {
        guard let palette = library.palette(id) else { return false }
        let confirmed = await ConfirmationAlert.confirm(
            title: "Delete “\(palette.name)”?",
            message: palette.colors.isEmpty ? "This palette is empty." : "Its \(palette.colors.count) \(palette.colors.count == 1 ? "color" : "colors") will be removed. This can't be undone.",
            confirmTitle: "Delete Palette"
        )
        if confirmed { library.deletePalette(id) }
        return confirmed
    }

    // MARK: System color panel

    func showColorPanelForCurrentColor() {
        colorPanel.show(for: .currentColor, color: color) { [weak self] value in
            self?.updateEdit(source: .colorPanel) { $0.setColor(value) }
        }
    }

    func showColorPanelForContrastPartner() {
        colorPanel.show(for: .contrastPartner, color: contrastPartner) { [weak self] value in
            guard let self else { return }
            self.isReceivingPanelChange = true
            self.contrastPartner = value
            self.isReceivingPanelChange = false
        }
    }
}

extension ColorFormatter {
    /// Fixed options used for internal storage, independent of user preferences.
    static let canonical = ColorFormatter(options: FormatOptions(uppercaseHex: true, hexIncludesHash: true, alphaMode: .always))
}
