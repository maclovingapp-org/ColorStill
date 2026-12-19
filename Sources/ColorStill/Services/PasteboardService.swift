import AppKit
import ColorStillCore

/// Clipboard access. Text is always written as plain text; swatches also carry an `NSColor`.
@MainActor
enum PasteboardService {
    static func copy(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
    }

    /// Writes one pasteboard item with both an NSColor (for color wells and design apps) and plain text.
    static func copySwatch(_ color: ColorValue, text: String) {
        let pb = NSPasteboard.general
        pb.clearContents()
        let item = NSPasteboardItem()
        item.setString(text, forType: .string)
        if let plist = color.nsColor.pasteboardPropertyList(forType: .color) {
            item.setPropertyList(plist, forType: .color)
        }
        pb.writeObjects([item])
    }

    enum ReadResult {
        case color(ColorValue)
        case invalid(ColorParseError)
        case empty
    }

    /// Reads an NSColor or a color string from the general pasteboard.
    static func readColor() -> ReadResult {
        let pb = NSPasteboard.general
        if pb.canReadObject(forClasses: [NSColor.self], options: nil),
           let ns = NSColor(from: pb), let value = ColorValue(nsColor: ns) {
            return .color(value.normalized)
        }
        guard let text = pb.string(forType: .string), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return .empty
        }
        do {
            return .color(try ColorParser.parse(text))
        } catch {
            return .invalid(error)
        }
    }
}
