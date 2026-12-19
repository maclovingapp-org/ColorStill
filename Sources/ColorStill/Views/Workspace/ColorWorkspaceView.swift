import SwiftUI
import ColorStillCore

/// The main color workspace: a luminous specimen above a single instrument panel.
struct ColorWorkspaceView: View {
    var body: some View {
        // The window is a fixed width, so the layout is fixed too: no GeometryReader re-measuring
        // the page on every edit.
        ScrollView {
            VStack(spacing: 14) {
                ColorSpecimen()
                RecentStrip()
                InstrumentPanel()
            }
            .padding(.horizontal, 14)
            .padding(.top, 14)
            .padding(.bottom, 20)
        }
        // The wash reads the live color in its own view, so a slider tick doesn't re-run this body.
        .background { AtmosphereLayer().ignoresSafeArea() }
    }
}

private struct AtmosphereLayer: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        AtmosphereBackground(color: model.hasColor ? model.color : nil, transition: model.colorTransition)
    }
}

// MARK: - Recent strip

/// One line of recent colors under the specimen, for switching back without leaving the workspace.
private struct RecentStrip: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Which edges have more chips scrolled out of view; those edges fade instead of cutting off.
    @State private var overflow = Overflow()

    struct Overflow: Equatable {
        var leading = false
        var trailing = false
    }

    private let fadeWidth: CGFloat = 40

    var body: some View {
        let recents = model.library.history.prefix(24)
        let currentKey = model.color.key
        if !recents.isEmpty {
            HStack(spacing: 10) {
                Text("Recent")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .fixedSize()
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(recents) { entry in
                            RecentChip(entry: entry, isCurrent: entry.color.key == currentKey)
                        }
                    }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.never)
                .onScrollGeometryChange(for: Overflow.self) { geometry in
                    let x = geometry.contentOffset.x + geometry.contentInsets.leading
                    return Overflow(leading: x > 1,
                                    trailing: x + geometry.containerSize.width < geometry.contentSize.width - 1)
                } action: { _, newValue in
                    withAnimation(reduceMotion ? nil : .easeOut(duration: 0.15)) { overflow = newValue }
                }
                .mask { edgeFade }
                Button("All") { model.navigate(to: .recents) }
                    .buttonStyle(.borderless)
                    .font(.caption.weight(.medium))
                    .help("Show all recent colors (⌘2)")
            }
            .padding(.horizontal, 4)
        }
    }

    /// Opaque in the middle, fading to clear at any edge that has more chips beyond it.
    private var edgeFade: some View {
        HStack(spacing: 0) {
            fade(visible: overflow.leading, startPoint: .trailing, endPoint: .leading)
            Rectangle()
            fade(visible: overflow.trailing, startPoint: .leading, endPoint: .trailing)
        }
    }

    /// An eased ramp (smoothstep stops) so colors melt out gradually rather than in a straight line.
    private func fade(visible: Bool, startPoint: UnitPoint, endPoint: UnitPoint) -> some View {
        let stops: [Gradient.Stop] = visible
            ? stride(from: 0.0, through: 1.0, by: 0.125).map { t in
                let eased = t * t * (3 - 2 * t)
                return Gradient.Stop(color: .black.opacity(1 - eased), location: t)
            }
            : [Gradient.Stop(color: .black, location: 0), Gradient.Stop(color: .black, location: 1)]
        return LinearGradient(stops: stops, startPoint: startPoint, endPoint: endPoint)
            .frame(width: fadeWidth)
    }
}

/// Plain value inputs (no closure), so SwiftUI skips chips whose entry and state didn't change.
private struct RecentChip: View {
    @Environment(AppModel.self) private var model
    let entry: HistoryEntry
    let isCurrent: Bool
    @State private var hovering = false

    var body: some View {
        Button {
            // Already in history, so choosing it shouldn't reorder the strip under the pointer.
            model.apply(entry.color, source: .restored, spaceName: entry.sourceSpaceName, record: false)
        } label: {
            ZStack {
                if entry.color.hasTransparency { Checkerboard(square: 4) }
                entry.color.swiftUIColor
            }
            .frame(width: 20, height: 20)
            .clipShape(Circle())
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.28), lineWidth: 1))
            .padding(2.5)
            .overlay {
                if isCurrent { Circle().strokeBorder(Color.accentColor, lineWidth: 1.5) }
            }
            .scaleEffect(hovering ? 1.12 : 1)
            .animation(.easeOut(duration: 0.12), value: hovering)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .draggable(ColorTransfer(color: entry.color)) { Swatch(color: entry.color, size: 32) }
        .help("\(entry.color.name) · \(entry.color.hexString)")
        .accessibilityLabel(entry.color.accessibilityDescription)
        .accessibilityHint("Makes this the current color")
    }
}

// MARK: - Atmosphere

/// A restrained wash of the selected color behind the workspace. Text never sits directly on it:
/// the specimen and the instrument panel provide their own legible surfaces.
struct AtmosphereBackground: View {
    let color: ColorValue?
    /// Changes only for discrete color changes, which are the only ones that animate.
    let transition: Int
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var contrast
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let tint = (color ?? .neutral).opaque.clamped.swiftUIColor
        let strength: Double = {
            var s = colorScheme == .dark ? 1.0 : 0.8
            if contrast == .increased { s *= 0.45 }
            if color == nil { s *= 0.35 }
            return s
        }()
        // Drawn over the window's glass; the glass itself carries a faint tint of the color.
        ZStack {
            RadialGradient(
                colors: [tint.opacity(0.34 * strength), tint.opacity(0.10 * strength), tint.opacity(0)],
                center: UnitPoint(x: 0.5, y: 0.12),
                startRadius: 40,
                endRadius: 720
            )
        }
        .motion(.easeInOut(duration: 0.45), value: transition, reduceMotion: reduceMotion)
        .accessibilityHidden(true)
    }
}
