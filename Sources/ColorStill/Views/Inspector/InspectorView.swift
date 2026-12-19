import SwiftUI
import ColorStillCore

struct InspectorView: View {
    let target: InspectorTarget

    var body: some View {
        switch target {
        case .none:
            ContentUnavailableView("No Selection", systemImage: "square.dashed", description: Text("Select a color to inspect it."))
        case .awaitingColor:
            ContentUnavailableView("No Color Yet", systemImage: "eyedropper", description: Text("Pick or paste a color to see its contrast, color space and details."))
        case .multiple(let count):
            ContentUnavailableView("\(count) Colors Selected", systemImage: "square.stack", description: Text("Use the context menu to copy, favorite or add them to a palette."))
        case .color(let inspected):
            InspectorScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    if !inspected.isCurrent {
                        InspectorHeader(inspected: inspected)
                        InspectorDivider()
                    }
                    InspectorSection("Contrast") {
                        ContrastChecker(color: inspected.color)
                    }
                    InspectorDivider()
                    InspectorSection("Color Space") {
                        ColorSpaceDetails(inspected: inspected)
                    }
                    InspectorDivider()
                    InspectorSection("Details") {
                        ColorDetails(inspected: inspected)
                    }
                    InspectorDivider()
                    InspectorSection("Collections") {
                        CollectionsSection(color: inspected.color)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 12)
            }

        }
    }
}

/// A scroll view that removes a duplicated toolbar inset: when the inspector column already begins
/// below the toolbar but still reports the toolbar as its top safe area, content would start twice as low.
private struct InspectorScrollView<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        GeometryReader { proxy in
            let top = proxy.safeAreaInsets.top
            let duplicated = top > 0 && proxy.frame(in: .global).minY >= top - 0.5
            ScrollView {
                content.padding(.top, duplicated ? top : 0)
            }
            .ignoresSafeArea(.container, edges: duplicated ? .top : [])
        }
    }
}

private struct InspectorSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct InspectorDivider: View {
    var body: some View { Divider() }
}

/// Preview of a library color (not shown for the current color, which the workspace already presents).
private struct InspectorHeader: View {
    @Environment(AppModel.self) private var model
    let inspected: InspectedColor

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                if inspected.color.hasTransparency { Checkerboard(square: 8) }
                inspected.color.swiftUIColor
            }
            .frame(height: 96)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.primary.opacity(0.1), lineWidth: 0.5))
            .draggable(ColorTransfer(color: inspected.color)) { Swatch(color: inspected.color, size: 48) }
            .accessibilityElement()
            .accessibilityLabel("Selected color")
            .accessibilityValue(inspected.color.accessibilityDescription)

            VStack(alignment: .leading, spacing: 2) {
                Text(inspected.color.name)
                    .font(.headline)
                Text(inspected.color.hexString)
                    .font(.callout.monospaced())
                    .foregroundStyle(.secondary)
            }
            HStack {
                Button("Use as Current") { model.restore(inspected.color, spaceName: inspected.spaceName) }
                    .help("Make this the current color")
                Button("Copy") { model.copy(inspected.color) }
                    .help("Copy \(Preferences.defaultFormat.menuTitle)")
            }
            .controlSize(.regular)
        }
        .padding(.vertical, 12)
    }
}

// MARK: - Color space

private struct ColorSpaceDetails: View {
    @Environment(AppModel.self) private var model
    let inspected: InspectedColor

    var body: some View {
        let color = inspected.color
        let p3 = color.displayP3
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                label("Gamut")
                if color.isWithinSRGB {
                    Text("Within sRGB")
                } else {
                    Label("Display P3 only", systemImage: "circle.lefthalf.striped.horizontal")
                        .help("sRGB formats show the nearest in-gamut color")
                }
            }
            if let space = inspected.spaceName {
                GridRow {
                    label("Sampled in")
                    Text(space)
                        .lineLimit(2)
                }
            }
            GridRow {
                label(color.isWithinSRGB ? "sRGB" : "sRGB (clipped)")
                Text(triple(color.clamped.red, color.clamped.green, color.clamped.blue))
                    .font(.callout.monospaced())
            }
            GridRow {
                label("Display P3")
                Text(triple(p3.red, p3.green, p3.blue))
                    .font(.callout.monospaced())
            }
        }
        .font(.callout)
        if !color.isWithinSRGB {
            Text("This color can only be shown on wide-gamut displays. Use the P3, OKLCH or code formats for exact values.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary).gridColumnAlignment(.leading)
    }

    private func triple(_ a: Double, _ b: Double, _ c: Double) -> String {
        [a, b, c].map { NumberText.fixed($0, places: 3) }.joined(separator: " ")
    }
}

// MARK: - Details

private struct ColorDetails: View {
    let inspected: InspectedColor

    var body: some View {
        let color = inspected.color
        let nearest = ColorNamer.nearestCSSName(color)
        Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 12, verticalSpacing: 8) {
            GridRow {
                label("Name")
                Text(color.name)
            }
            GridRow {
                label("CSS name")
                Text(nearest.isExact ? nearest.name : "≈ \(nearest.name)")
                    .font(.callout.monospaced())
                    .help(nearest.isExact ? "Exact CSS named color" : "Closest CSS named color")
            }
            GridRow {
                label("Luminance")
                Text("\(NumberText.trimmed(Contrast.relativeLuminance(color) * 100, places: 1))%")
                    .monospacedDigit()
                    .help("WCAG relative luminance")
            }
            GridRow {
                label("Opacity")
                Text("\(NumberText.integer(color.alpha * 100))%")
                    .monospacedDigit()
            }
            if let source = inspected.source {
                GridRow {
                    label("Source")
                    Label(source.title, systemImage: source.systemImage)
                }
            }
            if let date = inspected.date {
                GridRow {
                    label("Added")
                    Text(date.formatted(date: .abbreviated, time: .shortened))
                }
            }
        }
        .font(.callout)
    }

    private func label(_ text: String) -> some View {
        Text(text).foregroundStyle(.secondary)
    }
}

// MARK: - Collections

private struct CollectionsSection: View {
    @Environment(AppModel.self) private var model
    let color: ColorValue

    var body: some View {
        let isFavorite = model.library.isFavorite(color)
        let palettes = model.library.palettes(containing: color)
        let favoriteButton = Button {
            model.toggleFavorite(color)
        } label: {
            Label(isFavorite ? "Favorited" : "Add to Favorites", systemImage: isFavorite ? "star.fill" : "star")
        }
        .help(isFavorite ? "Remove from Favorites (⌘D)" : "Add to Favorites (⌘D)")
        let paletteMenu = Menu("Add to Palette") {
            PaletteMenuItems(colors: [color])
        }
        .fixedSize()
        VStack(alignment: .leading, spacing: 10) {
            ViewThatFits(in: .horizontal) {
                HStack { favoriteButton; paletteMenu }
                VStack(alignment: .leading, spacing: 8) { favoriteButton; paletteMenu }
            }
            if palettes.isEmpty {
                Text("Not in any palette")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(palettes) { palette in
                        HStack {
                            Label(palette.name, systemImage: "swatchpalette")
                                .font(.callout)
                            Spacer()
                            Button {
                                model.library.removeColor(color, fromPalette: palette.id)
                            } label: {
                                Label("Remove from \(palette.name)", systemImage: "minus.circle")
                                    .labelStyle(.iconOnly)
                            }
                            .buttonStyle(.borderless)
                            .help("Remove from “\(palette.name)”")
                        }
                    }
                }
            }
        }
    }
}
