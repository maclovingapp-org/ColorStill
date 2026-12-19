import SwiftUI
import ColorStillCore

/// WCAG 2 contrast between the inspected color and a second, user-chosen color.
struct ContrastChecker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let color: ColorValue

    var body: some View {
        let swapped = model.contrastSwapped
        let foreground = swapped ? model.contrastPartner : color
        let background = swapped ? color : model.contrastPartner
        let result = Contrast.evaluate(foreground: foreground, background: background)

        VStack(alignment: .leading, spacing: 12) {
            preview(foreground: foreground, background: background)

            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(result.displayRatio)
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                Text("contrast")
                    .foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Contrast ratio \(result.displayRatio.replacingOccurrences(of: ":1", with: " to 1"))")

            Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                GridRow {
                    Text("")
                    Text("Normal").font(.caption).foregroundStyle(.secondary)
                    Text("Large").font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityHidden(true)
                criteriaRow(level: "AA", normal: .aaNormal, large: .aaLarge, result: result)
                criteriaRow(level: "AAA", normal: .aaaNormal, large: .aaaLarge, result: result)
            }

            partnerControls(swapped: swapped)

            Text("Large text is at least 18 pt, or 14 pt bold.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        // Animate verdicts for discrete changes only, never per slider tick.
        .motion(.easeInOut(duration: 0.25), value: model.colorTransition, reduceMotion: reduceMotion)
    }

    private func preview(foreground: ColorValue, background: ColorValue) -> some View {
        ZStack(alignment: .leading) {
            if background.hasTransparency { Checkerboard(square: 6) }
            background.swiftUIColor
            VStack(alignment: .leading, spacing: 2) {
                Text("Aa")
                    .font(.system(size: 28, weight: .semibold))
                Text("The quick brown fox")
                    .font(.system(size: 13))
            }
            .foregroundStyle(foreground.swiftUIColor)
            .padding(.horizontal, 14)
        }
        .frame(height: 84)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
        .accessibilityElement()
        .accessibilityLabel("Preview: \(foreground.name) text on \(background.name) background")
    }

    private func criteriaRow(level: String, normal: WCAGCriterion, large: WCAGCriterion, result: ContrastResult) -> some View {
        GridRow {
            Text(level)
                .font(.callout.weight(.semibold))
                .frame(minWidth: 32, alignment: .leading)
            verdict(result.passes(normal), criterion: normal)
            verdict(result.passes(large), criterion: large)
        }
    }

    private func verdict(_ pass: Bool, criterion: WCAGCriterion) -> some View {
        Label(pass ? "Pass" : "Fail", systemImage: pass ? "checkmark.circle.fill" : "xmark.circle")
            .font(.callout)
            .foregroundStyle(pass ? Color.green : Color.secondary)
            .symbolRenderingMode(.hierarchical)
            .accessibilityLabel("\(criterion.level) \(criterion.textSize): \(pass ? "passes" : "fails"), needs \(NumberText.trimmed(criterion.threshold, places: 1)) to 1")
            .help("\(criterion.level) \(criterion.textSize.lowercased()) needs \(NumberText.trimmed(criterion.threshold, places: 1)):1")
    }

    private func partnerControls(swapped: Bool) -> some View {
        HStack(spacing: 8) {
            Text(swapped ? "Text" : "Background")
                .foregroundStyle(.secondary)
            Spacer()
            Button {
                model.showColorPanelForContrastPartner()
            } label: {
                Swatch(color: model.contrastPartner, size: 20, cornerRadius: 5)
            }
            .buttonStyle(.borderless)
            .help("Choose the \(swapped ? "text" : "background") color in the Colors panel")
            .accessibilityLabel("\(swapped ? "Text" : "Background") color")
            .accessibilityValue(model.contrastPartner.accessibilityDescription)
            .accessibilityHint("Opens the Colors panel")

            Menu {
                Button("White") { model.contrastPartner = .white }
                Button("Black") { model.contrastPartner = .black }
                let recents = model.library.history.prefix(8).filter { $0.color.key != color.key }
                if !recents.isEmpty {
                    Section("Recent Colors") {
                        ForEach(recents) { entry in
                            Button {
                                model.contrastPartner = entry.color
                            } label: {
                                Label { Text(entry.color.hexString) } icon: { Image(nsImage: SwatchImage.make(entry.color)) }
                            }
                        }
                    }
                }
            } label: {
                Text(model.contrastPartner.hexString)
                    .font(.callout.monospaced())
            }
            .fixedSize()
            .help("Choose a preset or recent color")

            Button {
                model.contrastSwapped.toggle()
            } label: {
                Label("Swap Text and Background", systemImage: "arrow.left.arrow.right")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help("Swap text and background")
        }
        .font(.callout)
    }
}
