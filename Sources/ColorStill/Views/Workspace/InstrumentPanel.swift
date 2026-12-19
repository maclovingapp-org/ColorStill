import SwiftUI
import ColorStillCore

/// The single surface holding the component editor and the format list.
struct InstrumentPanel: View {
    private let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            ComponentEditor()
            Divider()
            FormatList()
        }
        .padding(16)
        .background(.regularMaterial, in: shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
    }
}

// MARK: - Component editor

struct ComponentEditor: View {
    @Environment(AppModel.self) private var model
    @AppStorage(PreferenceKey.editorModel) private var editorModel: EditorModel = .rgb

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Text("Adjust")
                    .font(.headline)
                Spacer()
                EditorModelPicker()
            }

            HexField()

            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 4) {
                switch editorModel {
                case .rgb: rgbRows
                case .hsb: hsbRows
                case .hsl: hslRows
                }
                alphaRow
            }
        }
    }

    // MARK: Rows

    @ViewBuilder
    private var rgbRows: some View {
        let c = model.color.clamped
        ChannelRow(label: "R", name: "Red", value: channel(\.red), range: 0...255, unit: "",
                   track: [ColorValue(red: 0, green: c.green, blue: c.blue), ColorValue(red: 1, green: c.green, blue: c.blue)])
        ChannelRow(label: "G", name: "Green", value: channel(\.green), range: 0...255, unit: "",
                   track: [ColorValue(red: c.red, green: 0, blue: c.blue), ColorValue(red: c.red, green: 1, blue: c.blue)])
        ChannelRow(label: "B", name: "Blue", value: channel(\.blue), range: 0...255, unit: "",
                   track: [ColorValue(red: c.red, green: c.green, blue: 0), ColorValue(red: c.red, green: c.green, blue: 1)])
    }

    private func channel(_ keyPath: KeyPath<ColorValue, Double>) -> Binding<Double> {
        Binding(
            get: { (model.color.clamped[keyPath: keyPath] * 255).rounded() },
            set: { newValue in
                model.updateEdit { state in
                    switch keyPath {
                    case \ColorValue.red: state.setRGB(red: newValue.rounded())
                    case \ColorValue.green: state.setRGB(green: newValue.rounded())
                    default: state.setRGB(blue: newValue.rounded())
                    }
                }
            }
        )
    }

    @ViewBuilder
    private var hsbRows: some View {
        let hsb = model.edit.hsb
        ChannelRow(label: "H", name: "Hue", value: hsbBinding(\.hue, scale: 1), range: 0...360, unit: "°",
                   track: stride(from: 0.0, through: 360, by: 30).map { ColorValue(hsb: HSB(hue: $0, saturation: hsb.saturation, brightness: hsb.brightness)) })
        ChannelRow(label: "S", name: "Saturation", value: hsbBinding(\.saturation, scale: 100), range: 0...100, unit: "%",
                   track: [0.0, 1].map { ColorValue(hsb: HSB(hue: hsb.hue, saturation: $0, brightness: hsb.brightness)) })
        ChannelRow(label: "B", name: "Brightness", value: hsbBinding(\.brightness, scale: 100), range: 0...100, unit: "%",
                   track: [0.0, 1].map { ColorValue(hsb: HSB(hue: hsb.hue, saturation: hsb.saturation, brightness: $0)) })
    }

    private func hsbBinding(_ keyPath: WritableKeyPath<HSB, Double>, scale: Double) -> Binding<Double> {
        Binding(
            get: { model.edit.hsb[keyPath: keyPath] * scale },
            set: { newValue in
                model.updateEdit { state in
                    var hsb = state.hsb
                    hsb[keyPath: keyPath] = newValue / scale
                    state.setHSB(HSB(hue: hsb.hue, saturation: hsb.saturation, brightness: hsb.brightness))
                }
            }
        )
    }

    @ViewBuilder
    private var hslRows: some View {
        let hsl = model.edit.hsl
        ChannelRow(label: "H", name: "Hue", value: hslBinding(\.hue, scale: 1), range: 0...360, unit: "°",
                   track: stride(from: 0.0, through: 360, by: 30).map { ColorValue(hsl: HSL(hue: $0, saturation: hsl.saturation, lightness: hsl.lightness)) })
        ChannelRow(label: "S", name: "Saturation", value: hslBinding(\.saturation, scale: 100), range: 0...100, unit: "%",
                   track: [0.0, 1].map { ColorValue(hsl: HSL(hue: hsl.hue, saturation: $0, lightness: hsl.lightness)) })
        ChannelRow(label: "L", name: "Lightness", value: hslBinding(\.lightness, scale: 100), range: 0...100, unit: "%",
                   track: [0.0, 0.5, 1].map { ColorValue(hsl: HSL(hue: hsl.hue, saturation: hsl.saturation, lightness: $0)) })
    }

    private func hslBinding(_ keyPath: WritableKeyPath<HSL, Double>, scale: Double) -> Binding<Double> {
        Binding(
            get: { model.edit.hsl[keyPath: keyPath] * scale },
            set: { newValue in
                model.updateEdit { state in
                    var hsl = state.hsl
                    hsl[keyPath: keyPath] = newValue / scale
                    state.setHSL(HSL(hue: hsl.hue, saturation: hsl.saturation, lightness: hsl.lightness))
                }
            }
        )
    }

    private var alphaRow: some View {
        let opaque = model.color.opaque.clamped
        return ChannelRow(
            label: "A", name: "Opacity",
            value: Binding(
                get: { model.color.alpha * 100 },
                set: { newValue in model.updateEdit { $0.setAlpha(newValue / 100) } }
            ),
            range: 0...100, unit: "%",
            track: [opaque.withAlpha(0), opaque],
            checkerboard: true
        )
    }
}

/// Its own view (reading only the preference) so the segmented control isn't updated on every edit tick.
private struct EditorModelPicker: View {
    @AppStorage(PreferenceKey.editorModel) private var editorModel: EditorModel = .rgb

    var body: some View {
        Picker("Color model", selection: $editorModel) {
            ForEach(EditorModel.allCases) { Text($0.title).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .fixedSize()
        .help("Choose which components the sliders adjust")
    }
}

/// One slider row: label, a gradient instrument slider showing the channel's full range, and a numeric field.
struct ChannelRow: View {
    let label: String
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String
    let track: [ColorValue]
    var checkerboard = false

    var body: some View {
        GridRow(alignment: .center) {
            Text(label)
                .font(.callout.weight(.semibold).monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 16, alignment: .leading)
                .help(name)
                .accessibilityHidden(true)

            InstrumentSlider(
                name: name,
                value: $value,
                range: range,
                stops: track,
                checkerboard: checkerboard,
                valueDescription: "\(NumberText.integer(value))\(unit == "%" ? " percent" : unit == "°" ? " degrees" : "")"
            )
            .gridColumnAlignment(.leading)

            ChannelField(name: name, value: $value, range: range, unit: unit)
        }
    }
}

/// A compact numeric field with calm validation and arrow-key nudging.
struct ChannelField: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let unit: String

    @State private var text = ""
    @State private var isInvalid = false
    @FocusState private var focused: Bool

    private var formatted: String { NumberText.integer(value) }

    var body: some View {
        HStack(spacing: 3) {
            TextField(name, text: $text)
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .multilineTextAlignment(.trailing)
                .font(.body.monospacedDigit())
                .frame(width: 50)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) { _, isFocused in
                    if !isFocused { commit() }
                }
                .onChange(of: text) { _, newText in
                    isInvalid = parse(newText) == nil
                }
                .onKeyPress(.upArrow) { nudge(1) }
                .onKeyPress(.downArrow) { nudge(-1) }
                .overlay {
                    if isInvalid {
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.red.opacity(0.75), lineWidth: 1.5)
                            .allowsHitTesting(false)
                    }
                }
                .help(isInvalid ? "Enter a number from \(NumberText.integer(range.lowerBound)) to \(NumberText.integer(range.upperBound))" : "\(name) (use ↑ and ↓ to nudge)")
                .accessibilityLabel(name)
                .accessibilityHint("Enter a value from \(NumberText.integer(range.lowerBound)) to \(NumberText.integer(range.upperBound))")

            Text(unit)
                .foregroundStyle(.secondary)
                .frame(width: 12, alignment: .leading)
                .accessibilityHidden(true)
        }
        .onAppear { text = formatted }
        .onChange(of: value) {
            if !focused || parse(text) != value.rounded() { text = formatted }
        }
    }

    private func parse(_ text: String) -> Double? {
        guard let v = NumberText.parse(text), range.contains(v) else { return nil }
        return v
    }

    private func commit() {
        defer { isInvalid = false }
        // The field shows a rounded value; leaving it untouched must not round the color itself.
        guard text != formatted else { return }
        if let v = parse(text) {
            if v != value { value = v }
            text = NumberText.integer(v)
        } else {
            text = formatted
        }
    }

    private func nudge(_ delta: Double) -> KeyPress.Result {
        let base = parse(text) ?? value
        let next = min(max(base.rounded() + delta, range.lowerBound), range.upperBound)
        value = next
        text = NumberText.integer(next)
        return .handled
    }
}

/// Direct HEX entry. Also accepts any other supported notation (rgb(), hsl(), names).
struct HexField: View {
    @Environment(AppModel.self) private var model
    @AppStorage(PreferenceKey.uppercaseHex) private var uppercaseHex = true
    @AppStorage(PreferenceKey.hexIncludesHash) private var includeHash = true
    @AppStorage(PreferenceKey.alphaMode) private var alphaMode: AlphaMode = .automatic
    @State private var text = ""
    /// The last rejected input and why. Shown only while the field still contains exactly that input.
    @State private var rejection: (text: String, error: ColorParseError)?
    @FocusState private var focused: Bool

    private var error: ColorParseError? {
        guard let rejection, rejection.text == text else { return nil }
        return rejection.error
    }

    private var formatted: String {
        ColorFormatter(options: FormatOptions(uppercaseHex: uppercaseHex, hexIncludesHash: includeHash, alphaMode: alphaMode)).hex(model.color)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                Text("HEX")
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
                TextField("#RRGGBB", text: $text)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .font(.body.monospaced())
                    .focused($focused)
                    .onSubmit(commit)
                    .onChange(of: focused) { _, isFocused in
                        if !isFocused {
                            if error != nil || text == formatted { text = formatted; rejection = nil } else { commit() }
                        }
                    }
                    .onExitCommand {
                        text = formatted
                        rejection = nil
                    }
                    .help("Type a HEX value, or any rgb(), hsl() or CSS color name, then press Return")
                    .accessibilityLabel("Hex value")
                    .accessibilityHint("Type a color and press Return")
            }
            if let error {
                Label(error.message, systemImage: "exclamationmark.circle")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
                    .transition(.opacity)
                    .accessibilityLabel("Invalid value. \(error.message)")
            }
        }
        .onAppear {
            text = formatted
            // Don't let the window pick this as its initial first responder; editing starts on click.
            DispatchQueue.main.async { focused = false }
        }
        .onChange(of: formatted) { if !focused { text = formatted } }
    }

    private func commit() {
        guard text != formatted else { return }
        if let problem = model.applyTyped(text) {
            rejection = (text, problem)
            Announcer.announce(problem.message)
        } else {
            rejection = nil
            text = formatted
        }
    }
}

/// A measuring-instrument slider: a slim track painted with every value the channel can take,
/// read by a fine needle. The needle stays neutral so the track itself carries the color.
struct InstrumentSlider: View {
    let name: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let stops: [ColorValue]
    var checkerboard = false
    let valueDescription: String

    @State private var hovering = false
    @State private var dragging = false
    @FocusState private var focused: Bool
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let trackHeight: CGFloat = 8
    private let needleSize = CGSize(width: 6, height: 20)

    private var fraction: Double {
        let span = range.upperBound - range.lowerBound
        return span > 0 ? min(max((value - range.lowerBound) / span, 0), 1) : 0
    }

    var body: some View {
        GeometryReader { proxy in
            let inset = needleSize.width / 2
            let travel = max(proxy.size.width - needleSize.width, 1)
            ZStack(alignment: .leading) {
                track
                    .frame(height: trackHeight)
                    .padding(.horizontal, inset)
                needle
                    .offset(x: CGFloat(fraction) * travel)
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        dragging = true
                        let f = Double((drag.location.x - inset) / travel)
                        value = range.lowerBound + min(max(f, 0), 1) * (range.upperBound - range.lowerBound)
                    }
                    .onEnded { _ in dragging = false }
            )
        }
        .frame(height: 24)
        .onHover { hovering = $0 }
        .focusable(interactions: .activate)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { step(-1) }
        .onKeyPress(.rightArrow) { step(1) }
        .onKeyPress(.downArrow) { step(-1) }
        .onKeyPress(.upArrow) { step(1) }
        .accessibilityElement()
        .accessibilityLabel(name)
        .accessibilityValue(valueDescription)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: _ = step(1)
            case .decrement: _ = step(-1)
            @unknown default: break
            }
        }
    }

    private var track: some View {
        ZStack {
            if checkerboard { Checkerboard(square: 4) }
            LinearGradient(colors: stops.map(\.swiftUIColor), startPoint: .leading, endPoint: .trailing)
        }
        .clipShape(Capsule())
        .overlay(Capsule().strokeBorder(Color.primary.opacity(contrast == .increased ? 0.45 : 0.14), lineWidth: 0.5))
    }

    private var needle: some View {
        let active = hovering || dragging || focused
        return RoundedRectangle(cornerRadius: needleSize.width / 2, style: .continuous)
            .fill(Color.white)
            .overlay(
                RoundedRectangle(cornerRadius: needleSize.width / 2, style: .continuous)
                    .strokeBorder(focused ? Color.accentColor : Color.black.opacity(0.35), lineWidth: focused ? 1.5 : 0.5)
            )
            .frame(width: needleSize.width, height: needleSize.height)
            .shadow(color: .black.opacity(0.28), radius: active ? 2.5 : 1.5, y: 0.5)
            .scaleEffect(y: active ? 1.12 : 1)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: active)
    }

    private func step(_ delta: Double) -> KeyPress.Result {
        value = min(max(value.rounded() + delta, range.lowerBound), range.upperBound)
        return .handled
    }
}
