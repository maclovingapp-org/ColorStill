import AppKit

/// Tracks the app's main windows so they can be brought forward without opening duplicates.
@MainActor
final class MainWindowRegistry {
    private let windows = NSHashTable<NSWindow>.weakObjects()

    func register(_ window: NSWindow) {
        windows.add(window)
    }

    func contains(_ window: NSWindow) -> Bool {
        windows.contains(window)
    }

    /// The most recently ordered visible main window, if any.
    var frontmost: NSWindow? {
        let all = windows.allObjects
        let visible = all.filter { $0.isVisible || $0.isMiniaturized }
        return NSApp.orderedWindows.first(where: { visible.contains($0) }) ?? visible.first
    }
}

@MainActor
enum Announcer {
    /// Posts a VoiceOver announcement.
    static func announce(_ text: String) {
        NSAccessibility.post(
            element: NSApp as Any,
            notification: .announcementRequested,
            userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue]
        )
    }
}

@MainActor
enum ConfirmationAlert {
    /// Shows a native confirmation as a sheet on the key window (or app-modal if there is none).
    static func confirm(title: String, message: String, confirmTitle: String, destructive: Bool = true) async -> Bool {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = message
        alert.alertStyle = .warning
        let confirm = alert.addButton(withTitle: confirmTitle)
        confirm.hasDestructiveAction = destructive
        alert.addButton(withTitle: "Cancel")
        if let window = NSApp.keyWindow ?? NSApp.mainWindow, window.isVisible, window.attachedSheet == nil {
            return await alert.beginSheetModal(for: window) == .alertFirstButtonReturn
        }
        NSApp.activate()
        return alert.runModal() == .alertFirstButtonReturn
    }
}
