import SwiftUI
import ColorStillCore

/// Every representation of the current color. Clicking a row copies it.
struct FormatList: View {
    @Environment(AppModel.self) private var model
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex
    // Observed so rows re-render when output options change in Settings.
    @AppStorage(PreferenceKey.uppercaseHex) private var uppercaseHex = true
    @AppStorage(PreferenceKey.hexIncludesHash) private var includeHash = true
    @AppStorage(PreferenceKey.alphaMode) private var alphaMode: AlphaMode = .automatic

    var body: some View {
        let formatter = ColorFormatter(options: FormatOptions(uppercaseHex: uppercaseHex, hexIncludesHash: includeHash, alphaMode: alphaMode))
        let color = model.color
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text("Formats")
                    .font(.headline)
                Spacer()
                Text("Click a value to copy")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !color.isWithinSRGB {
                Label("Outside sRGB. HEX, RGB and HSL show the nearest sRGB color; P3, OKLCH and code values are exact.", systemImage: "circle.lefthalf.striped.horizontal")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 0) {
                ForEach(Array(ColorFormat.allCases.enumerated()), id: \.element) { index, format in
                    if index > 0 { Divider().padding(.leading, 8) }
                    FormatRow(
                        format: format,
                        value: formatter.string(for: color, format: format),
                        isDefault: format == defaultFormat,
                        shortcutIndex: index
                    )
                }
            }
        }
    }
}

private struct FormatRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(PreferenceKey.defaultFormat) private var defaultFormat: ColorFormat = .hex
    let format: ColorFormat
    let value: String
    let isDefault: Bool
    let shortcutIndex: Int
    @State private var hovering = false

    private var copied: Bool {
        guard let feedback = model.copyFeedback, feedback.format == format else { return false }
        return feedback.origin == .formatRow || (feedback.origin == .primary && isDefault)
    }

    var body: some View {
        Button {
            model.copy(format: format, origin: .formatRow)
        } label: {
            HStack(spacing: 12) {
                Text(format.title)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(width: 78, alignment: .leading)

                ZStack(alignment: .leading) {
                    if copied {
                        Label("Copied", systemImage: "checkmark")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.tint)
                            .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .leading)))
                    } else {
                        Text(value)
                            .font(.system(.callout, design: .monospaced))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isDefault {
                    Text("⇧⌘C")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .help("Default copy format")
                }
                Image(systemName: "doc.on.doc")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .opacity(hovering ? 1 : 0)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 4)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
            .background {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.primary.opacity(hovering ? 0.06 : 0))
            }
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("\(value)\nClick to copy \(format.menuTitle) (⌥⌘\((shortcutIndex + 1) % 10))")
        .contextMenu {
            Button("Copy \(format.menuTitle)") { model.copy(format: format, origin: .formatRow) }
            Button("Use as Default Copy Format") { defaultFormat = format }
                .disabled(isDefault)
        }
        .accessibilityLabel(format.accessibilityName)
        .accessibilityValue(value)
        .accessibilityHint(isDefault ? "Default format. Activate to copy." : "Activate to copy.")
        .motion(.easeOut(duration: 0.18), value: copied, reduceMotion: reduceMotion)
    }
}
