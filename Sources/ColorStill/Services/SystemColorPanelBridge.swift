import AppKit
import ColorStillCore

/// Bridges the shared system color panel to one of the app's colors.
@MainActor
final class SystemColorPanelBridge: NSObject {
    enum Target: Equatable {
        case currentColor
        case contrastPartner
    }

    private(set) var target: Target?
    private var onChange: ((ColorValue) -> Void)?
    private var isPushing = false
    private var closeObserver: NSObjectProtocol?

    func show(for target: Target, color: ColorValue, onChange: @escaping (ColorValue) -> Void) {
        // The shared panel is created lazily here, never during view updates.
        let panel = NSColorPanel.shared
        if closeObserver == nil {
            closeObserver = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.detach() }
            }
        }
        self.target = target
        self.onChange = onChange
        panel.showsAlpha = true
        panel.isContinuous = true
        panel.setTarget(self)
        panel.setAction(#selector(panelChanged(_:)))
        push(color, for: target)
        panel.orderFront(nil)
    }

    /// Keeps the panel in sync when the color changes elsewhere, without echoing back.
    func push(_ color: ColorValue, for target: Target) {
        guard self.target == target, NSColorPanel.sharedColorPanelExists else { return }
        isPushing = true
        NSColorPanel.shared.color = color.nsColor
        isPushing = false
    }

    func detach() {
        target = nil
        onChange = nil
        guard NSColorPanel.sharedColorPanelExists else { return }
        NSColorPanel.shared.setTarget(nil)
        NSColorPanel.shared.setAction(nil)
    }

    @objc private func panelChanged(_ sender: NSColorPanel) {
        guard !isPushing, let value = ColorValue(nsColor: sender.color) else { return }
        onChange?(value.normalized)
    }
}
