import SwiftUI
import ColorStillCore

/// The hero color field with its name, primary value, and a floating glass action cluster.
struct ColorSpecimen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex

    private let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)

    var body: some View {
        let color = model.color
        ZStack(alignment: .topLeading) {
            if model.hasColor {
                filled(color)
            } else {
                empty
            }
        }
        .frame(height: 144)
        .frame(maxWidth: .infinity)
        .clipShape(shape)
        .overlay {
            // A fine edge light gives the field a physical, slightly dimensional surface.
            shape.strokeBorder(
                LinearGradient(colors: [.white.opacity(0.38), .white.opacity(0.06), .black.opacity(0.10)], startPoint: .top, endPoint: .bottom),
                lineWidth: 1
            )
        }
        .shadow(color: model.hasColor ? color.opaque.clamped.swiftUIColor.opacity(colorScheme == .dark ? 0.45 : 0.35) : .clear, radius: 34, y: 16)
        .shadow(color: .black.opacity(0.08), radius: 1, y: 1)
        .overlay(alignment: .bottomTrailing) {
            if model.hasColor {
                SpecimenActions(defaultFormat: defaultFormat)
                    .padding(12)
            }
        }
        .draggable(ColorTransfer(color: color)) {
            Swatch(color: color, size: 56)
        }
        .dropDestination(for: ColorTransfer.self) { items, _ in
            guard let first = items.first else { return false }
            model.apply(first.color, source: .pasted)
            return true
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Selected color")
        .accessibilityValue(model.hasColor ? color.accessibilityDescription : "None yet")
        .accessibilityHint("Press Command-C to copy \(defaultFormat.accessibilityName). Drag to copy the color elsewhere.")
        // Crossfade only discrete changes; slider drags update directly.
        .motion(.easeInOut(duration: 0.35), value: model.colorTransition, reduceMotion: reduceMotion)
    }

    // MARK: Filled

    private func filled(_ color: ColorValue) -> some View {
        ZStack(alignment: .topLeading) {
            if color.hasTransparency { Checkerboard(square: 10) }
            color.swiftUIColor

            VStack(alignment: .leading, spacing: 4) {
                Text(color.name)
                    .font(.title3.weight(.semibold))
                Text(color.string(defaultFormat))
                    .font(.system(size: 22, weight: .medium, design: .monospaced))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                HStack(spacing: 10) {
                    if !color.isWithinSRGB {
                        tag("Display P3", systemImage: "circle.lefthalf.striped.horizontal")
                            .help("This color is outside the sRGB gamut. sRGB formats show the nearest in-gamut value.")
                    }
                    if color.hasTransparency {
                        tag("\(Int((color.alpha * 100).rounded()))% opacity", systemImage: "circle.dotted")
                    }
                }
                .padding(.top, 2)
                Spacer(minLength: 0)
            }
            .foregroundStyle(textColor(color))
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 16)
            .accessibilityHidden(true)
        }
    }

    /// Text color over the specimen, accounting for transparency over the checkerboard.
    private func textColor(_ color: ColorValue) -> Color {
        let visible = Contrast.composite(color, over: ColorValue(red: 0.88, green: 0.88, blue: 0.88))
        return visible.legibleTextColor
    }

    private func tag(_ text: String, systemImage: String) -> some View {
        Label(text, systemImage: systemImage)
            .font(.caption.weight(.medium))
            .labelStyle(.titleAndIcon)
            .opacity(0.85)
    }

    // MARK: Empty (first launch)

    private var empty: some View {
        ZStack {
            Rectangle().fill(.quaternary.opacity(0.6))
            VStack(spacing: 10) {
                Image(systemName: "eyedropper.halffull")
                    .font(.system(size: 26, weight: .regular))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                VStack(spacing: 4) {
                    Text("Pick a color from anywhere on your screen")
                        .font(.title3.weight(.semibold))
                    Text("Or paste a HEX, RGB or HSL value with ⌘V.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                Button {
                    Task { await model.pickColor(openWindow: { openWindow(id: SceneID.main) }) }
                } label: {
                    Label("Pick Color", systemImage: "eyedropper")
                        .padding(.horizontal, 6)
                }
                .glassButton(prominent: true)
                .keyboardShortcut(.defaultAction)
                .help("Pick a color from the screen (⇧⌘P)")
            }
            .padding(24)
        }
    }
}

/// Floating actions for the current color. This is the one custom Liquid Glass cluster in the app.
private struct SpecimenActions: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let defaultFormat: ColorFormat

    private var copied: Bool {
        model.copyFeedback?.origin == .primary && model.copyFeedback?.format == defaultFormat
    }

    var body: some View {
        let isFavorite = model.library.isFavorite(model.color)
        GlassCluster(spacing: 8) {
            Button {
                model.copy(format: defaultFormat, origin: .primary)
            } label: {
                Label(copied ? "Copied" : "Copy \(defaultFormat.title)", systemImage: copied ? "checkmark" : "doc.on.doc")
                    .contentTransition(.symbolEffect(.replace))
                    .frame(minWidth: 96)
            }
            .glassButton()
            .help("Copy \(defaultFormat.menuTitle) (⌘C)")
            .accessibilityLabel(copied ? "Copied" : "Copy \(defaultFormat.accessibilityName)")

            Button {
                model.toggleFavorite()
            } label: {
                Label(isFavorite ? "Remove from Favorites" : "Add to Favorites", systemImage: isFavorite ? "star.fill" : "star")
                    .labelStyle(.iconOnly)
                    .contentTransition(.symbolEffect(.replace))
            }
            .glassButton()
            .help(isFavorite ? "Remove from Favorites (⌘D)" : "Add to Favorites (⌘D)")

            Menu {
                PaletteMenuItems(colors: [model.color])
            } label: {
                Label("Add to Palette", systemImage: "swatchpalette")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .modifier(GlassMenuChrome())
            .help("Add to Palette")

            Button {
                model.showColorPanelForCurrentColor()
            } label: {
                Label("Show Colors Panel", systemImage: "paintpalette")
                    .labelStyle(.iconOnly)
            }
            .glassButton()
            .help("Adjust in the system Colors panel (⌥⌘C)")
        }
        .motion(.snappy(duration: 0.25), value: copied, reduceMotion: reduceMotion)
    }
}

/// Menu items listing palettes plus "New Palette", shared by several menus.
struct PaletteMenuItems: View {
    @Environment(AppModel.self) private var model
    let colors: [ColorValue]

    var body: some View {
        if model.library.palettes.isEmpty {
            Text("No Palettes Yet")
        }
        ForEach(model.library.palettes) { palette in
            let contains = colors.count == 1 && palette.colors.contains { $0.color.key == colors[0].key }
            Button {
                if contains {
                    model.library.removeColor(colors[0], fromPalette: palette.id)
                } else {
                    model.add(colors, toPalette: palette.id)
                }
            } label: {
                if contains {
                    Label(palette.name, systemImage: "checkmark")
                } else {
                    Text(palette.name)
                }
            }
        }
        Divider()
        Button("New Palette with \(colors.count == 1 ? "This Color" : "These Colors")") {
            model.createPalette(with: colors)
        }
    }
}
