import SwiftUI
import AppKit
import ColorStillCore

/// A transparency grid drawn behind translucent colors.
struct Checkerboard: View {
    var square: CGFloat = 6

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.97)))
            let columns = Int(ceil(size.width / square)), rows = Int(ceil(size.height / square))
            var path = Path()
            for row in 0..<rows {
                for column in 0..<columns where (row + column).isMultiple(of: 2) {
                    path.addRect(CGRect(x: CGFloat(column) * square, y: CGFloat(row) * square, width: square, height: square))
                }
            }
            context.fill(path, with: .color(Color(white: 0.80)))
        }
        .accessibilityHidden(true)
    }
}

/// A small color chip used in lists, menus and the inspector.
struct Swatch: View {
    let color: ColorValue
    var size: CGFloat = 22
    var cornerRadius: CGFloat?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius ?? size * 0.28, style: .continuous)
        ZStack {
            if color.hasTransparency { Checkerboard(square: max(3, size / 5)) }
            color.swiftUIColor
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

/// Reports the hosting NSWindow so the app can bring existing windows forward.
struct WindowReader: NSViewRepresentable {
    let onWindow: (NSWindow) -> Void

    func makeNSView(context: Context) -> ReportingView {
        let view = ReportingView()
        view.onWindow = onWindow
        return view
    }

    func updateNSView(_ nsView: ReportingView, context: Context) {}

    final class ReportingView: NSView {
        var onWindow: ((NSWindow) -> Void)?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let window { onWindow?(window) }
        }
    }
}

/// A transient status message ("Copied", "Sampling cancelled", invalid paste).
struct NoticeBanner: View {
    let notice: Notice

    var body: some View {
        Label(notice.text, systemImage: notice.systemImage)
            .font(.callout.weight(.medium))
            .foregroundStyle(notice.isWarning ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
            .symbolRenderingMode(.hierarchical)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .modifier(FloatingCapsuleBackground())
            .accessibilityElement(children: .combine)
    }
}

// MARK: - Liquid Glass with native fallbacks

/// Background for a small floating control: Liquid Glass on macOS 26+, a system material before that.
struct FloatingCapsuleBackground: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 26.0, *) {
            content.glassEffect(.regular, in: .capsule)
        } else {
            content
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }
}

/// Gives a borderless `Menu` the same interactive glass capsule as the glass buttons beside it.
struct GlassMenuChrome: ViewModifier {
    func body(content: Content) -> some View {
        let padded = content
            .padding(.horizontal, 12)
            .frame(height: 25)
            .contentShape(Capsule())
        if #available(macOS 26.0, *) {
            padded.glassEffect(.regular.interactive(), in: .capsule)
        } else {
            padded
        }
    }
}

/// Groups floating buttons so their glass shapes blend and morph together.
struct GlassCluster<Content: View>: View {
    var spacing: CGFloat = 8
    @ViewBuilder var content: Content

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                HStack(spacing: spacing) { content }
            }
        } else {
            HStack(spacing: 2) { content }
                .buttonStyle(.borderless)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(.regularMaterial, in: Capsule())
                .overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5))
        }
    }
}

extension View {
    /// Liquid Glass button style on macOS 26+; inside the material fallback cluster, plain borderless buttons.
    @ViewBuilder
    func glassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                buttonStyle(.glassProminent)
            } else {
                buttonStyle(.glass)
            }
        } else {
            if prominent {
                buttonStyle(.borderedProminent)
            } else {
                buttonStyle(.borderless)
            }
        }
    }

    /// Animation that is dropped entirely when Reduce Motion is on.
    func motion<V: Equatable>(_ animation: Animation?, value: V, reduceMotion: Bool) -> some View {
        self.animation(reduceMotion ? nil : animation, value: value)
    }
}

/// Renders a swatch as an NSImage for menus (the menu bar extra uses native NSMenu items).
/// Images are cached per 8-bit color and size, so rebuilding a menu reuses them.
enum SwatchImage {
    @MainActor private static let cache: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 128
        return cache
    }()

    @MainActor
    static func make(_ color: ColorValue, size: CGFloat = 14) -> NSImage {
        let k = color.key
        let cacheKey = "\(k.red),\(k.green),\(k.blue),\(k.wideGamut),\(size)" as NSString
        if let cached = cache.object(forKey: cacheKey) { return cached }
        let image = render(color, size: size)
        cache.setObject(image, forKey: cacheKey)
        return image
    }

    @MainActor
    private static func render(_ color: ColorValue, size: CGFloat) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: size * 0.28, yRadius: size * 0.28)
            color.opaque.nsColor.setFill()
            path.fill()
            NSColor.black.withAlphaComponent(0.2).setStroke()
            path.lineWidth = 0.5
            path.stroke()
            return true
        }
        image.isTemplate = false
        image.accessibilityDescription = color.name
        return image
    }
}

/// A palette drawn from its own first colors, for menus.
enum PaletteGlyphImage {
    @MainActor
    static func make(_ colors: [ColorValue], size: CGFloat = 16) -> NSImage {
        let stripes = Array(colors.prefix(4)).map { $0.opaque.nsColor }
        let image = NSImage(size: NSSize(width: size, height: size), flipped: false) { rect in
            let path = NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: size * 0.28, yRadius: size * 0.28)
            if stripes.isEmpty {
                NSColor.secondaryLabelColor.setStroke()
                path.setLineDash([2, 1.5], count: 2, phase: 0)
                path.lineWidth = 1
                path.stroke()
                return true
            }
            NSGraphicsContext.saveGraphicsState()
            path.addClip()
            let w = rect.width / CGFloat(stripes.count)
            for (i, color) in stripes.enumerated() {
                color.setFill()
                NSRect(x: rect.minX + CGFloat(i) * w, y: rect.minY, width: w + 0.5, height: rect.height).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
            NSColor.black.withAlphaComponent(0.2).setStroke()
            path.lineWidth = 0.5
            path.stroke()
            return true
        }
        image.isTemplate = false
        return image
    }
}

/// The window body: Liquid Glass on macOS 26+ (tinted a little by the selected color),
/// behind-window vibrancy before that. Both follow Reduce Transparency automatically.
struct WindowGlassBackground: NSViewRepresentable {
    var tint: ColorValue?

    func makeNSView(context: Context) -> NSView {
        if #available(macOS 26.0, *) {
            // Regular glass: translucent, but frosted enough that the app's text stays legible
            // over whatever is behind the window. (Clear glass is meant for media-rich backdrops.)
            let glass = NSGlassEffectView()
            glass.style = .regular
            return glass
        }
        let effect = NSVisualEffectView()
        effect.material = .underWindowBackground
        effect.blendingMode = .behindWindow
        effect.state = .followsWindowActiveState
        return effect
    }

    func updateNSView(_ view: NSView, context: Context) {
        guard #available(macOS 26.0, *), let glass = view as? NSGlassEffectView else { return }
        let next = tint.map { $0.opaque.clamped.nsColor.withAlphaComponent(0.14) }
        // Re-tinting makes the window server recomposite the whole glass window; skip no-op updates.
        if glass.tintColor != next { glass.tintColor = next }
    }
}
