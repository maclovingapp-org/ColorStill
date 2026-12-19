import AppKit

/// The ColorStill droplet: a round body whose bottom-left corner is a softly rounded point.
/// Traced from the menu bar artwork (`ColorStill-Menubar.svg`) and echoes the app icon (`Resources/AppIcon.icon`).
enum DropletShape {
    /// The outline fitted to `rect`, centered, in a y-up coordinate space.
    static func path(in rect: CGRect) -> CGPath {
        // The artwork's own coordinates: a 142 × 140 canvas, y pointing down.
        let size = CGSize(width: 142, height: 140)
        let unit = CGMutablePath()
        unit.move(to: CGPoint(x: 0, y: 72))
        unit.addCurve(to: CGPoint(x: 72, y: 0), control1: CGPoint(x: 0, y: 32), control2: CGPoint(x: 32, y: 0))
        unit.addLine(to: CGPoint(x: 74, y: 0))
        unit.addCurve(to: CGPoint(x: 142, y: 69), control1: CGPoint(x: 112, y: 0), control2: CGPoint(x: 142, y: 31))
        unit.addCurve(to: CGPoint(x: 71, y: 140), control1: CGPoint(x: 142, y: 108), control2: CGPoint(x: 110, y: 140))
        unit.addLine(to: CGPoint(x: 10, y: 140))
        unit.addCurve(to: CGPoint(x: 0, y: 130), control1: CGPoint(x: 4.5, y: 140), control2: CGPoint(x: 0, y: 135.5))
        unit.closeSubpath()
        let scale = min(rect.width / size.width, rect.height / size.height)
        // Flip to y-up and center in `rect`.
        var transform = CGAffineTransform(translationX: rect.midX - size.width * scale / 2,
                                          y: rect.midY + size.height * scale / 2)
            .scaledBy(x: scale, y: -scale)
        return unit.copy(using: &transform) ?? unit
    }

    /// A filled droplet for the menu bar. It's a template image, so macOS draws it in the menu bar's
    /// own color (dark or light) and highlights it like other status items. Drawn as vectors, so it's
    /// crisp on every display.
    @MainActor static let menuBarImage: NSImage = {
        let size = NSSize(width: 16, height: 16)
        let image = NSImage(size: size, flipped: false) { rect in
            guard let context = NSGraphicsContext.current?.cgContext else { return false }
            context.addPath(path(in: rect.insetBy(dx: 1, dy: 1)))
            context.setFillColor(NSColor.black.cgColor)
            context.fillPath()
            return true
        }
        image.isTemplate = true
        image.accessibilityDescription = "ColorStill"
        return image
    }()
}
